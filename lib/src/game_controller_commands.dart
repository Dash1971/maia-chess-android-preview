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
    if (!makeMove(chosen)) return;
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
    unawaited(saveGame(flipped: _boardFlipped));
    if (!finished) {
      // The physical human move has already been observed and committed.
      if (fromChessnut) _physicalMoveInProgress = false;
      final claim = await presentation?.promptClaim();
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
    final maiaUci = await playEngineMove(
      timingRandom: _timingRandom,
      responseDelay: drill?.responseDelay ?? Future<void>.delayed,
      evaluator: maiaEvaluator,
    );
    if (_disposed || generation != _generation) return;
    if (maiaUci == null) {
      if (maiaFailed) unawaited(saveGame(flipped: _boardFlipped));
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
      unawaited(saveGame(flipped: _boardFlipped));
      final observed = _chessnutPosition;
      if (observed != null) _queueChessnutPosition(observed);
      return;
    }
    final claim = await presentation?.promptClaim();
    if (claim == true) return;
    if (claim == false) generation = _generation;
    final premovePlayed = await _playQueuedPremove();
    if (premovePlayed && !finished) {
      final ownMoveClaim = await presentation?.promptClaim();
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
    unawaited(saveGame(flipped: _boardFlipped));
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
    unawaited(saveGame(flipped: _boardFlipped));
    if (finished) {
      presentation?.conclusion(playFeedback: false);
    } else if (drawClaimAvailable && !_claimPromptSuppressed) {
      await presentation?.promptClaim(requestEngineOnResume: true);
    } else if (!clock.paused && !_maiaFailed && !isPlayerTurn) {
      unawaited(playMaiaMove());
    }
  }

  void pause({bool preservePremoves = false}) {
    presentation?.cancelFeedback();
    if (!_started || clock.paused || finished) {
      return;
    }
    clock.pause();
    _invalidate();
    _changed();
    if (!preservePremoves) clearPremoves();
    presentation?.updateBoard();
  }

  void resume({bool requestEngineMove = true, bool? activated}) {
    if (_disposed ||
        !_started ||
        _startingGame ||
        _chessnutResetPending ||
        _storageBlocked ||
        (drill != null && _storageFailed) ||
        (presentation != null && !_gameCanRun) ||
        _reviewOpen ||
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
      unawaited(
        presentation?.promptClaim(requestEngineOnResume: requestEngineMove),
      );
      return;
    }
    final resumedNewGame = _resumeStartedGameWhenVisible;
    _resumeStartedGameWhenVisible = false;
    clock.resume(position.turn, activated: activated ?? clocksActivated);
    _changed();
    if (resumedNewGame) {
      unawaited(
        saveGame(flipped: _boardFlipped)
            .catchError((Object error, StackTrace stackTrace) {
              presentation?.storageFailure(error, stackTrace);
              return false;
            }),
      );
    }
    if (requestEngineMove && !isPlayerTurn && !finished) {
      unawaited(playMaiaMove());
    }
    if (_chessnutGameActive &&
        (_pendingPhysicalMaiaMove != null || _chessnutTakebackRestoreActive)) {
      _startChessnutLedRefresh(immediate: true);
    }
    _updateBoardUi(() {});
  }

  void clearPremoves() {
    _premoves.clear();
    presentation?.clearPremove();
  }
}
