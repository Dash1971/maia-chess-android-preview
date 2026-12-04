part of '../main.dart';

extension GameControllerCommands on GameController {
  bool get canTakeBack {
    if (finished || drawOfferEvaluating || ply == 0) {
      return false;
    }
    if (_chessnutGameActive) {
      return _chessnutReady &&
          !_physicalMoveInProgress &&
          !_chessnutTakebackRestoreActive;
    }
    return !isPlayerTurn || ply >= 2;
  }

  bool get canOfferDraw =>
      drill == null &&
      _started &&
      !finished &&
      !_thinking &&
      !drawOfferEvaluating &&
      isPlayerTurn &&
      (presentation?.viewingLive() ?? true) &&
      (!_chessnutGameActive ||
          (_chessnutReady &&
              !_physicalMoveInProgress &&
              !_chessnutTakebackRestoreActive &&
              _pendingPhysicalMaiaMove == null)) &&
      isMaiaDrawOfferEndgame(position.fen) &&
      lastDrawOfferFen != position.fen;

  Future<void> commitHumanMove(String uci, {bool fromChessnut = false}) async {
    if (!_started ||
        finished ||
        _thinking ||
        drawOfferEvaluating ||
        _claimDialogOpen ||
        !isPlayerTurn ||
        !(presentation?.viewingLive() ?? true) ||
        (presentation != null && !_feedbackForeground) ||
        (!fromChessnut && _chessnutGameActive) ||
        (fromChessnut && (!_chessnutGameActive || !_chessnutReady))) {
      return;
    }
    final move = dc.Move.parse(uci);
    if (move is dc.NormalMove) {
      uci = standardCastlingMove(
        dc.Setup.parseFen(position.fen).board.pieceAt(move.from),
        move,
      ).uci;
    }
    final chosen = dc.Move.parse(uci);
    if (chosen == null || !position.isLegal(chosen)) {
      presentation?.invalidMoveFeedback();
      return;
    }

    var generation = _generation;
    if (!makeMove(chosen)) {
      if (fromChessnut) {
        _physicalMoveInProgress = false;
        final observed = _chessnutPosition;
        if (observed != null) {
          await _setChessnutLeds(
            ChessnutProtocol.mismatchSquares(
              observed,
              ChessnutProtocol.pieceMapFromFen(position.fen),
            ),
          );
        }
      }
      if (!finished) presentation?.invalidMoveFeedback();
      presentation?.syncBoard();
      return;
    }
    // The physical input is committed before the asynchronous check alert.
    if (fromChessnut) _physicalMoveInProgress = false;
    final naturalResult = finished ? _resultText : null;
    presentation?.acceptedMoveFeedback();
    await _soundChessnutCheckAlert();
    if (_disposed || generation != _generation) return;
    _updateBoardUi(() {
      _status =
          naturalResult ??
          (_chessnutGameActive
              ? _PlayMessage.maiaIsThinking
              : _PlayMessage.gameInProgress);
    });
    presentation?.syncBoard();
    unawaited(saveGame());
    if (!finished) {
      if (fromChessnut && await _finishConfirmedBoardRepetition()) return;
      final claim = await promptDrawClaim();
      if (claim == true) return;
      if (claim == false) generation = _generation;
      if (_disposed || generation != _generation) return;
    }
    if (finished) {
      if (_chessnutGameActive) {
        unawaited(_setChessnutLeds(const []));
      }
      presentation?.conclusion();
    } else {
      unawaited(playMaiaMove());
    }
  }

  Future<void> playMaiaMove() async {
    if (finished ||
        _chessnutResetPending ||
        _chessnutTakebackRestoreActive ||
        isPlayerTurn ||
        clock.paused ||
        _reviewOpen ||
        _thinking) {
      return;
    }
    if (_chessnutGameActive && !_chessnutReady) {
      if (!_disposed) {
        _updateBoardUi(() => _status = _PlayMessage.reconnectChessnut);
      }
      return;
    }
    var generation = _generation;
    final maiaUci = await _playEngineMove();
    if (_disposed || generation != _generation) return;
    if (maiaUci == null) {
      if (maiaFailed) unawaited(saveGame());
      return;
    }
    final naturalResult = finished ? _resultText : null;
    presentation?.acceptedMoveFeedback();
    // A multi-premove board already shows the queued destination. Resolve
    // the next premove before publishing a position, or Chessground animates
    // those pieces back to the real position and out to the plan again.
    final deferBoardUpdate =
        _multiplePremoves && !_chessnutGameActive && !finished;
    if (!deferBoardUpdate) presentation?.syncBoard();
    if (_chessnutGameActive) {
      // Persist guidance with the committed move even if the app pauses
      // while the check alert is waiting for Bluetooth completion.
      _pendingPhysicalMaiaMove = maiaUci;
      await _soundChessnutCheckAlert();
      if (_disposed || generation != _generation) return;
      _updateBoardUi(() {
        _thinking = false;
        _status = _PlayMessage.makeMaiaLitMove;
      });
      if (_boardKind == BoardKind.squareOff && _genericBoards) {
        await _sendMotorMove(maiaUci);
        return;
      }
      await _setChessnutLeds([
        maiaUci.substring(0, 2),
        maiaUci.substring(2, 4),
      ]);
      if (_disposed || generation != _generation) return;
      _startChessnutLedRefresh();
      if (_disposed || generation != _generation) return;
      unawaited(saveGame());
      final observed = _chessnutPosition;
      if (observed != null) _queueChessnutPosition(observed);
      return;
    }
    final claim = await promptDrawClaim();
    if (claim == true) return;
    if (claim == false) generation = _generation;
    final premovePlayed = await _playQueuedPremove();
    if (premovePlayed && !finished) {
      final ownMoveClaim = await promptDrawClaim();
      if (ownMoveClaim == true) return;
      if (ownMoveClaim == false) generation = _generation;
    }
    if (_disposed || generation != _generation) return;
    // Successful premoves publish their resulting position themselves.
    // Empty/invalid queues must instead reveal the real board immediately.
    if (deferBoardUpdate && !premovePlayed) presentation?.syncBoard();
    _updateBoardUi(() {
      _thinking = false;
      _status =
          (finished ? _resultText : naturalResult) ??
          (premovePlayed ? _PlayMessage.gameInProgress : _PlayMessage.yourMove);
    });
    unawaited(saveGame());
    if (finished) presentation?.conclusion();
    if (shouldRequestMaiaReply(
      premovePlayed: premovePlayed,
      gameOver: finished,
    )) {
      unawaited(playMaiaMove());
    }
  }

  Future<bool> _playQueuedPremove() async {
    if (_chessnutGameActive || !_premovesEnabled) {
      clearPremoves();
      return false;
    }
    final move = _multiplePremoves
        ? _premoves.takeNext()
        : presentation?.takePremove();
    if (move is! dc.NormalMove || !isPlayerTurn || finished) {
      clearPremoves();
      return false;
    }
    final piece = dc.Setup.parseFen(position.fen).board.pieceAt(move.from);
    final normalized = piece == null
        ? move
        : PremoveSequence.normalize(piece, move);
    final chosen = normalized;
    if (!position.isLegal(chosen)) {
      clearPremoves();
      presentation?.invalidMoveFeedback();
      return false;
    }
    if (!_applyMove(chosen, penalizedPremove: _premovePenalty)) {
      clearPremoves();
      if (!finished) presentation?.invalidMoveFeedback();
      return false;
    }
    presentation?.acceptedMoveFeedback();
    presentation?.syncBoard();
    return true;
  }

  Future<void> playInApp() async {
    _cancelBoardInteractions();
    if (_disposed || !_started || !_chessnutGameActive || _startingGame) {
      return;
    }
    final wasResetPending = _chessnutResetPending;
    // The app position already includes Maia's pending physical move. Switching
    // input must neither replay it nor wait for the board to acknowledge it.
    _generation++;
    inferenceScope.invalidate();
    _stopChessnutLedRefresh();
    _updateBoardUi(() {
      _useChessnutGo = false;
      _chessnutGameActive = false;
      _pendingPhysicalMaiaMove = null;
      _chessnutTakebackRestoreActive = false;
      _chessnutResetPending = false;
      _physicalMoveInProgress = false;
      _queuedChessnutPosition = null;
      _lastChessnutIllegalPosition = null;
      _thinking = false;
      if (drawOfferEvaluating) lastDrawOfferFen = null;
      drawOfferEvaluating = false;
      drawOfferRequest = null;
      _status = finished
          ? _resultText
          : _maiaFailed
          ? _PlayMessage.maiaErrorPleaseRetry
          : isPlayerTurn
          ? _PlayMessage.yourMove
          : _PlayMessage.maiaIsThinking;
    });
    presentation?.syncBoard(animate: false, resetPremove: true);
    // Board shutdown is best effort; a missing Bluetooth callback must not
    // block on-screen play or saving the user's input-mode choice.
    unawaited(_disconnectChessnut());
    if (wasResetPending) {
      _resumeStartedGameWhenVisible = true;
      resume();
    }
    unawaited(saveGame());
    if (finished) {
      presentation?.conclusion(playFeedback: false);
    } else if (drawClaimAvailable && !_claimPromptSuppressed) {
      await promptDrawClaim(requestEngineOnResume: true);
    } else if (!clock.paused && !_maiaFailed && !isPlayerTurn) {
      unawaited(playMaiaMove());
    }
  }

  void routeVisibilityChanged(bool visible) {
    if (!visible) {
      _cancelBoardInteractions();
      pause();
      if (!_reviewOpen) unawaited(saveGame());
      return;
    }
    if (_gameCanRun) resume();
    _resumeBoardInput();
    final position = _chessnutPosition;
    if (_chessnutResetPending && position != null) {
      _queueChessnutPosition(position);
    }
  }

  void appLifecycleChanged(AppLifecycleState state) {
    _traceGrandKingdom('lifecycle-${state.name}');
    if (state == AppLifecycleState.resumed) {
      resume();
      _resumeBoardInput();
      final position = _chessnutPosition;
      if (_chessnutGameActive && position != null) {
        _queueChessnutPosition(position);
      }
    } else {
      _cancelBoardInteractions();
      presentation?.cancelFeedback();
      if (state == AppLifecycleState.paused || _chessnutGameActive) {
        if (drill != null && ((_started && !finished) || _startingGame)) {
          _drillNeedsResume = true;
        }
        pause();
        if (!_reviewOpen) unawaited(saveGame());
      }
    }
    presentation?.updateBoard();
    _changed();
  }

  void resumeDrill() {
    if (drill == null || (presentation != null && !_gameCanRun)) return;
    _drillNeedsResume = false;
    resume();
    unawaited(saveGame());
  }

  void pause({bool preservePremoves = false}) {
    presentation?.cancelFeedback();
    if (!preservePremoves) clearPremoves();
    if (!_started || clock.paused || finished) {
      return;
    }
    clock.pause();
    _invalidate();
    _changed();
    presentation?.updateBoard();
  }

  void resume({bool requestEngineMove = true}) {
    if (_disposed ||
        !_started ||
        _startingGame ||
        _chessnutResetPending ||
        _storageBlocked ||
        (drill != null && _storageFailed) ||
        (presentation != null &&
            (!_feedbackForeground ||
                ((drill != null || _resumeStartedGameWhenVisible) &&
                    !_gameCanRun))) ||
        _reviewOpen ||
        _settingsOpen ||
        _drillNeedsResume ||
        _claimDialogOpen ||
        finished ||
        _maiaFailed ||
        !clock.paused) {
      return;
    }
    if (presentation != null &&
        drawClaimAvailable &&
        !_claimPromptSuppressed &&
        _pendingPhysicalMaiaMove == null) {
      unawaited(promptDrawClaim(requestEngineOnResume: requestEngineMove));
      return;
    }
    final resumedNewGame = _resumeStartedGameWhenVisible;
    _resumeStartedGameWhenVisible = false;
    clock.resume(
      position.turn,
      activated: drill != null ? clocksActivated : ply > 0,
    );
    _changed();
    if (resumedNewGame) {
      unawaited(saveGame());
    }
    if (requestEngineMove && !isPlayerTurn && !finished) {
      unawaited(playMaiaMove());
    }
    if (_chessnutGameActive &&
        (_pendingPhysicalMaiaMove != null || _chessnutTakebackRestoreActive)) {
      _startChessnutLedRefresh(immediate: true);
    }
    presentation?.updateBoard();
  }

  void clearPremoves() {
    _premoves.clear();
    presentation?.clearPremove();
  }

  Future<void> startGame({
    bool archiveCurrent = true,
    bool resetChessnutBoard = false,
    bool waitForBoardSetup = false,
  }) async {
    if (_storageBlocked || _startingGame || _disposed) {
      return;
    }
    if (!resetChessnutBoard && startingFen != null) {
      try {
        AnalysisSession.validateFen(startingFen!);
        _validateStoredCastling({'historyPrefix': startingPositionHistory});
      } on FormatException catch (error, stack) {
        handleStorageFailure(error, stack);
        return;
      }
    }
    if (_useChessnutGo &&
        !resetChessnutBoard &&
        !waitForBoardSetup &&
        !_chessnutStartPositionReady) {
      final message = !_chessnutReady
          ? _PlayMessage.connectChessnutFirst
          : _PlayMessage.chessnutStartingPosition;
      _updateBoardUi(() => _chessnutMessage = message);
      final observed = _chessnutPosition;
      if (_chessnutReady && observed != null) {
        unawaited(
          _setChessnutLeds(
            ChessnutProtocol.mismatchSquares(
              observed,
              ChessnutProtocol.pieceMapFromFen(dc.kInitialFEN),
            ),
          ),
        );
      }
      presentation?.showMessage(message);
      return;
    }
    // Defense in depth: the toggle normally sets Unlimited and disables the
    // selector, but preference loading or a future navigation path must never
    // allow a Chessnut game to inherit a timed preset.
    if (_useChessnutGo && timePreset != TimePreset.unlimited) {
      _updateBoardUi(() => timePreset = TimePreset.unlimited);
    }
    _updateBoardUi(() => _startingGame = true);
    final gameStartedAt = DateTime.now();
    final wasRunning = _started && !clock.paused && !finished;
    pause();
    final generation = _generation;
    try {
      // A reset has already discarded its checkpoint. Saving it again here
      // would resurrect the discarded game before the new one starts.
      if (archiveCurrent) {
        await saveGame(allowDuringStart: true, throwOnFailure: true);
      }
      if (_disposed || generation != _generation) return;
      await ActiveSessionStore.startNew(gameStartedAt: gameStartedAt);
      // Storage has committed the new identity. Finish this transition even
      // if a dialog or a lifecycle event changed the current route meanwhile.
      if (_disposed) return;
      _updateBoardUi(() => _storageFailed = false);
      // Preserve the archived opponent rating; only the new game uses current bounds.
      samplingGameId = SamplingCapture.newId();
      samplingStartedAt = gameStartedAt.toUtc();
      elo = normalizeMaiaRating(elo);
      cancelDrawClaim();
      presentation?.cancelFeedback();
      _stopChessnutLedRefresh();
      if (!resetChessnutBoard) {
        final randomWhite = Random().nextBool();
        _playerColor = switch (sideChoice) {
          PlayerSide.white => dc.Side.white,
          PlayerSide.black => dc.Side.black,
          PlayerSide.random => randomWhite ? dc.Side.white : dc.Side.black,
        };
      }
      _updateBoardUi(() {
        final initial = resetChessnutBoard || startingFen == null
            ? dc.Chess.initial
            : dc.Chess.fromSetup(dc.Setup.parseFen(startingFen!));
        if (!resetChessnutBoard) {
          sampling = MaiaPlaySettings(
            temperature: temperature,
            topP: topP,
            maxOpeningVariety: maxOpeningVariety,
          );
          useMoveHistory = startingUseMoveHistory ?? useMoveHistoryPreference;
        }
        final startingHistory = startingPositionHistory;
        historyPrefix =
            !resetChessnutBoard &&
                startingHistory != null &&
                startingHistory.isNotEmpty &&
                sameChessPosition(startingHistory.last, initial.fen)
            ? restoreMaiaHistoryPrefix(
                startingHistory.sublist(
                  max(0, startingHistory.length - 8),
                  startingHistory.length - 1,
                ),
                initial.fen,
              )
            : const [];
        if (!resetChessnutBoard) _boardFlipped = false;
        presentation?.resetGameView();
        drawOfferEvaluating = false;
        lastDrawOfferFen = null;
        savedAsIncomplete = false;
        importedPgn = false;
        _chessnutGameActive = _useChessnutGo;
        _pendingPhysicalMaiaMove = null;
        _chessnutTakebackRestoreActive = false;
        _chessnutResetPending = resetChessnutBoard || waitForBoardSetup;
        _lastChessnutIllegalPosition = null;
        final date = gameStartedAt;
        final dateTag =
            '${date.year.toString().padLeft(4, '0')}.'
            '${date.month.toString().padLeft(2, '0')}.'
            '${date.day.toString().padLeft(2, '0')}';
        startNewGame(
          initialPosition: initial,
          playerSide: _playerColor,
          whiteMillis: baseMinutes * 60000,
          blackMillis: baseMinutes * 60000,
          incrementMillis: incrementSeconds * 1000,
          timed: clockEnabled,
          headers: {
            'Event': 'Mobile Maia Game',
            'Site': 'Mobile Maia',
            'Date': dateTag,
            'Round': '-',
            'White': playerIsWhite ? 'Player' : 'Maia-3 79M ($elo)',
            'Black': playerIsWhite ? 'Maia-3 79M ($elo)' : 'Player',
            'Result': '*',
            if (!resetChessnutBoard &&
                startingFen != null &&
                startingFen != dc.kInitialFEN) ...{
              'SetUp': '1',
              'FEN': startingFen!,
            },
          },
        );
        _status = finished
            ? _resultText
            : _chessnutResetPending
            ? _PlayMessage.restoreLitSquares
            : _chessnutGameActive && isPlayerTurn
            ? _PlayMessage.yourMoveChessnut
            : isPlayerTurn
            ? _PlayMessage.yourMove
            : _PlayMessage.gameInProgress;
      });
      presentation?.syncBoard(animate: false, resetPremove: true);
      await saveGame(allowDuringStart: true, throwOnFailure: true);
      if (!await _startSquareOffGame()) return;
    } catch (error, stackTrace) {
      handleStorageFailure(error, stackTrace);
      if (wasRunning &&
          !_disposed &&
          generation == _generation &&
          _gameCanRun) {
        _updateBoardUi(() => _startingGame = false);
        resume();
      }
      return;
    } finally {
      if (!_disposed) _updateBoardUi(() => _startingGame = false);
    }
    if (!_disposed && !_storageFailed) {
      if (finished) {
        presentation?.conclusion(playFeedback: false);
        return;
      }
      if (_chessnutResetPending) {
        _startChessnutLedRefresh(immediate: true);
        final observed = _chessnutPosition;
        if (observed != null) _queueChessnutPosition(observed);
      }
      _resumeStartedGameWhenVisible = true;
      if (_gameCanRun) resume();
    }
  }

  bool get canDiscardEmptyGame =>
      drill == null &&
      _started &&
      !finished &&
      !importedPgn &&
      startingFen == null &&
      !returnToPrevious &&
      ply == 0 &&
      _isEmptyStartingGame(
        _tree.headers,
        hasMoves: _tree.root.children.isNotEmpty,
        hasComments: _tree.comments.isNotEmpty,
      );

  Future<bool> goHome() async {
    if (drill != null) return exitDrill(home: true);
    if (_startingGame || _clearingGameSession) {
      return false;
    }
    // A lifecycle autosave after clear() would create a new ID for this same
    // game. Keep autosaves suspended until Home has stopped owning the game.
    final wasRunning =
        _started && !clock.paused && !finished && !_chessnutGameActive;
    final wasIncomplete = savedAsIncomplete;
    int? generation;
    _clearingGameSession = true;
    try {
      _cancelBoardInteractions();
      _boardSetupConfirmed = false;
      pause();
      generation = _generation;
      savedAsIncomplete = !finished;
      updateSamplingGame();
      // A fresh ordinary game has nothing to archive before its first move.
      // Keep continuation/import/setup checkpoints and any retained branches or notes.
      if (canDiscardEmptyGame) {
        await ActiveSessionStore.discardActive(keepArchive: true);
      } else {
        await ActiveSessionStore.save(snapshot());
        await ActiveSessionStore.clear();
      }
      if (_disposed) return false;
      _generation++;
      inferenceScope.invalidate();
      clock.stop();
      _stopChessnutLedRefresh();
      if (_chessnutGameActive) {
        await _setChessnutLeds(const []);
      }
      _updateBoardUi(() {
        if (!_storageBlocked) _storageFailed = false;
        _settingsOpen = false;
        _showSetup();
      });
      presentation?.resetGameView(home: true);
      presentation?.syncBoard(animate: false, resetPremove: true);
      return true;
    } catch (error) {
      if (!_disposed && generation == _generation) {
        savedAsIncomplete = wasIncomplete;
        final blocked =
            error is UnsupportedSessionFormatException ||
            (error is SavedTreeConversionException && !error.recovered);
        if (wasRunning && !blocked && _gameCanRun) resume();
      }
      rethrow;
    } finally {
      _clearingGameSession = false;
    }
  }

  Future<void> takeBack() async {
    if (_startingGame) return;
    if (_genericBoards &&
        _chessnutGameActive &&
        _boardKind == BoardKind.squareOff) {
      _boardFailure(
        StateError('Square Off motor history cannot safely take back'),
        StackTrace.current,
      );
      return;
    }
    _cancelBoardInteractions();
    if (!_started || !canTakeBack) return;
    final chessnutTakeback = _chessnutGameActive;
    final observed = _chessnutPosition;
    cancelDrawClaim();
    if (chessnutTakeback) _stopChessnutLedRefresh();
    final plies = chessnutTakeback
        ? (_thinking ? 1 : min(2, ply))
        : !isPlayerTurn
        ? 1
        : min(2, ply);
    final failedBeforeTakeback = _maiaFailed;
    final previousPly = ply;
    takeback(plies);
    if (finished || ply == previousPly) return;
    final generation = _generation;
    _updateBoardUi(() {
      _pendingPhysicalMaiaMove = null;
      _chessnutTakebackRestoreActive = chessnutTakeback;
      _lastChessnutIllegalPosition = null;
      _status = chessnutTakeback
          ? _PlayMessage.restoreLitSquares
          : _PlayMessage.moveTakenBack;
    });
    presentation?.syncBoard(animate: false, resetPremove: true);
    if (chessnutTakeback) {
      final target = ChessnutProtocol.pieceMapFromFen(position.fen);
      final mismatch = observed == null
          ? target.keys.toList(growable: false)
          : ChessnutProtocol.mismatchSquares(observed, target);
      await _setChessnutLeds(mismatch);
      if (_disposed || generation != _generation || !_chessnutGameActive) {
        return;
      }
      if (mismatch.isEmpty) {
        _updateBoardUi(() {
          _chessnutTakebackRestoreActive = false;
          _status = isPlayerTurn
              ? _PlayMessage.takebackCompleteYourMove
              : _PlayMessage.takebackCompleteThinking;
        });
        if (!isPlayerTurn && !_thinking) {
          unawaited(playMaiaMove());
        }
      } else {
        _startChessnutLedRefresh();
      }
    }
    if (failedBeforeTakeback && !_maiaFailed) resume();
    unawaited(saveGame());
  }

  Future<void> offerDraw() async {
    if (_startingGame || !canOfferDraw) return;
    final fen = position.fen;
    final generation = _generation;
    final request = drawOfferRequest = Object();
    _updateBoardUi(() {
      drawOfferEvaluating = true;
      lastDrawOfferFen = fen;
      _status = _PlayMessage.consideringDraw;
    });
    unawaited(saveGame());

    try {
      final review = drawEvaluator != null
          ? await drawEvaluator!(fen)
          : await StockfishAnalyzer.instance.evaluate(
              fen,
              scope: inferenceScope,
              background: true,
            );
      if (_disposed || !identical(request, drawOfferRequest)) return;
      if (generation != _generation || fen != position.fen || finished) {
        _updateBoardUi(() {
          drawOfferEvaluating = false;
          if (fen == position.fen && !finished) {
            lastDrawOfferFen = null;
          }
        });
        unawaited(saveGame());
        return;
      }
      final accepted = shouldMaiaAcceptDraw(
        fen: fen,
        maiaIsWhite: !playerIsWhite,
        whiteEvaluation: review.evaluation,
        whiteMate: review.mate,
      );
      if (!accepted) {
        _updateBoardUi(() {
          drawOfferEvaluating = false;
          _status = _PlayMessage.maiaDeclinedDraw;
        });
        unawaited(saveGame());
        presentation?.showMessage(_PlayMessage.maiaDeclinedDraw);
        return;
      }

      agreeDraw();
    } catch (error, stackTrace) {
      if (_disposed || !identical(request, drawOfferRequest)) return;
      if (generation != _generation || fen != position.fen || finished) {
        _updateBoardUi(() {
          drawOfferEvaluating = false;
          if (fen == position.fen && !finished) {
            lastDrawOfferFen = null;
          }
        });
        unawaited(saveGame());
        return;
      }
      unawaited(
        AppDiagnostics.record('draw-offer-evaluation', error, stackTrace),
      );
      _updateBoardUi(() {
        drawOfferEvaluating = false;
        lastDrawOfferFen = null;
        _status = _PlayMessage.couldNotEvaluateDraw;
      });
      unawaited(saveGame());
      presentation?.showMessage(_PlayMessage.couldNotEvaluateDraw);
    }
  }

  Future<bool?> promptDrawClaim({
    bool force = false,
    bool requestEngineOnResume = false,
  }) async {
    if (!drawClaimAvailable ||
        _claimDialogOpen ||
        _physicalMoveInProgress ||
        _pendingPhysicalMaiaMove != null ||
        (!force && _claimPromptSuppressed) ||
        !_feedbackForeground ||
        !_feedbackRouteVisible ||
        _reviewOpen ||
        _settingsOpen) {
      return null;
    }
    pause(preservePremoves: true);
    if (!drawClaimAvailable) return true;
    final generation = _generation;
    final fen = position.fen;
    _claimDialogOpen = true;
    _claimPromptSuppressed = true;
    _changed();
    presentation?.updateBoard();
    final request = _claimRequest = Object();
    unawaited(saveGame());
    final claim = await presentation?.chooseDrawClaim(
      fiftyMove: position.halfmoves >= 100,
    );
    if (!identical(_claimRequest, request)) return true;
    _claimRequest = null;
    _claimDialogOpen = false;
    if (_disposed ||
        generation != _generation ||
        fen != position.fen ||
        !drawClaimAvailable) {
      return true;
    }
    if (claim == true) {
      await claimDraw();
      return true;
    }
    resume(requestEngineMove: requestEngineOnResume);
    presentation?.updateBoard();
    if (_chessnutGameActive && _chessnutPosition != null) {
      _queueChessnutPosition(_chessnutPosition!);
    }
    // A popup menu can remain below this choice. It must not bypass the
    // claim or strand a queued premove after a valid decline.
    return !_feedbackForeground ||
        !_feedbackRouteVisible ||
        _reviewOpen ||
        _settingsOpen;
  }

  void cancelDrawClaim() {
    _claimRequest = null;
    _claimDialogOpen = false;
    _claimPromptSuppressed = false;
    presentation?.cancelClaim();
  }

  void addPremove(dc.NormalMove move) {
    if (!_premovesEnabled ||
        (presentation != null && !_feedbackForeground) ||
        _chessnutGameActive ||
        finished ||
        isPlayerTurn ||
        !(presentation?.viewingLive() ?? true)) {
      return;
    }
    if (_premoves.length == PremoveSequence.maximumLength) {
      presentation?.showMessage(_PlayMessage.premoveLimit);
    }
    _premoves.add(position.fen, _playerColor, move);
    _changed();
  }

  NativeTree? beginReview() {
    if (_startingGame || _storageBlocked) return null;
    pause();
    _reviewOpen = true;
    updateSamplingGame();
    return annotatedTree().copy();
  }

  void endReview({bool resumeClock = true}) {
    _reviewOpen = false;
    if (resumeClock) resume();
    unawaited(saveGame());
  }

  void retryMaia() {
    if (drill != null && _gameCanRun) _drillNeedsResume = false;
    _maiaFailed = false;
    resume();
  }
}
