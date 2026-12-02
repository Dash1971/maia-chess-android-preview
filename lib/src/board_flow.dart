part of '../main.dart';

enum BoardProblem { motor, generic }

extension _ElectronicBoardFlow on _GamePageState {
  String _motorPromotionText(BuildContext context, String uci) {
    final t = l10n(context);
    final piece = switch (uci[4]) {
      'q' => t.pieceQueen,
      'r' => t.pieceRook,
      'b' => t.pieceBishop,
      _ => t.pieceKnight,
    };
    return t.boardPromotionMove(uci.substring(2, 4), piece);
  }

  String get _boardDisplayName => electronicBoardDisplayName(
    l10n(context),
    _controller._boardNameKind ??
        (_controller._chessnutGameActive || !_controller._genericBoards
            ? _controller._boardKind
            : null),
    _controller._chessnutDeviceName,
  );

  String _boardText(_PlayMessage message) {
    final t = l10n(context);
    if (message == _PlayMessage.chessnutReady && _controller._chessnutReady) {
      return t.namedBoardConnected(_boardDisplayName);
    }
    if (message == _PlayMessage.chessnutIsDisconnected) {
      return t.namedBoardDisconnected(_boardDisplayName);
    }
    if (!_controller._genericBoards) return message.text(context);
    final promotion = _controller._pendingMotorPromotion;
    if (promotion != null && _controller._chessnutReady) {
      return _motorPromotionText(context, promotion);
    }
    if (_controller._chessnutState == ElectronicBoardConnectionState.error &&
        _controller._boardProblem != null) {
      return switch (_controller._boardProblem!) {
        BoardProblem.motor => t.boardMotorRecovery,
        BoardProblem.generic => t.boardConnectionError,
      };
    }
    if (_controller._chessnutState == ElectronicBoardConnectionState.choosing) {
      return t.boardWaitingForSelection;
    }
    return switch (message) {
      _PlayMessage.searchingChessnut => t.boardSearching,
      _PlayMessage.connectingChessnut => t.boardConnecting,
      _PlayMessage.chessnutConnectionError ||
      _PlayMessage.couldNotConnectChessnut => t.boardConnectionError,
      _PlayMessage.chessnutStartingPosition => t.boardStartingPosition,
      _PlayMessage.reconnectChessnut ||
      _PlayMessage.connectChessnutFirst => t.boardReconnect,
      _PlayMessage.yourMoveChessnut ||
      _PlayMessage.takebackCompleteYourMove => t.yourMove,
      _PlayMessage.completeMaiaLitMove ||
      _PlayMessage.makeMaiaLitMove ||
      _PlayMessage.completeYourChessnutMove => t.boardPhysicalMove,
      _PlayMessage.restoreLitSquares => t.boardResetPhysical,
      _ => message.text(context),
    };
  }

  Future<String?> _presentChooseBoard(List<BoardCandidate> candidates) async {
    Object? opened;
    try {
      final selected = await showDialog<String>(
        context: context,
        builder: (dialog) {
          _boardDialogContext = dialog;
          opened = dialog;
          return AlertDialog(
            scrollable: true,
            title: Text(l10n(dialog).chooseBoard),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final candidate in candidates)
                    ListTile(
                      key: ValueKey('board-candidate-${candidate.id}'),
                      leading: const Icon(Icons.bluetooth),
                      title: Text(candidate.name),
                      subtitle: Text(switch (candidate.kind) {
                        BoardKind.chessnut => 'Chessnut',
                        BoardKind.squareOff => 'Square Off Grand Kingdom',
                      }),
                      onTap: () => Navigator.pop(dialog, candidate.id),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: Text(l10n(dialog).cancel),
              ),
            ],
          );
        },
      );
      return selected;
    } finally {
      if (mounted && identical(_boardDialogContext, opened)) {
        _boardDialogContext = null;
      }
    }
  }

  Future<String?> _presentChooseMove(List<String> candidates) async {
    Object? opened;
    try {
      final selected = await showDialog<String>(
        context: context,
        builder: (dialog) {
          _boardDialogContext = dialog;
          opened = dialog;
          return AlertDialog(
            scrollable: true,
            title: Text(l10n(dialog).boardChooseMove),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l10n(dialog).boardAmbiguousMove),
                    for (final uci in candidates)
                      ListTile(
                        title: Text(uci),
                        onTap: () => Navigator.pop(dialog, uci),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: Text(l10n(dialog).cancel),
              ),
            ],
          );
        },
      );
      return selected;
    } finally {
      if (mounted && identical(_boardDialogContext, opened)) {
        _boardDialogContext = null;
      }
    }
  }

  Future<String?> _presentConfirmMotor(String fen, String? promotion) async {
    Object? opened;
    try {
      bool replaced = false;
      final confirmed = await showDialog<String>(
        context: context,
        builder: (dialog) {
          _boardDialogContext = dialog;
          opened = dialog;
          return StatefulBuilder(
            builder: (context, updateDialog) => AlertDialog(
              scrollable: true,
              title: Text(
                promotion == null
                    ? l10n(dialog).boardConfirmPosition
                    : l10n(dialog).boardPromotionTitle,
              ),
              content: promotion == null
                  ? Text(l10n(dialog).boardConfirmPositionHelp)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_motorPromotionText(dialog, promotion)),
                        const SizedBox(height: 12),
                        Text(l10n(dialog).boardPromotionHelp),
                        const SizedBox(height: 12),
                        Center(
                          child: Semantics(
                            image: true,
                            label: l10n(dialog).boardConfirmPositionHelp,
                            child: cg.StaticChessboard(
                              key: const ValueKey('board-promotion-position'),
                              size: min(
                                260.0,
                                max(
                                  80.0,
                                  MediaQuery.sizeOf(dialog).width - 128,
                                ),
                              ),
                              orientation: _boardOrientation,
                              fen: fen,
                              lastMove: dc.NormalMove.fromUci(promotion),
                              settings: boardPreferencesOf(dialog)
                                  .editorSettings
                                  .copyWith(enableCoordinates: true),
                            ),
                          ),
                        ),
                        CheckboxListTile(
                          key: const ValueKey('board-promotion-replaced'),
                          contentPadding: EdgeInsets.zero,
                          title: Text(l10n(dialog).boardPromotionReplaced),
                          value: replaced,
                          onChanged: (value) =>
                              updateDialog(() => replaced = value == true),
                        ),
                      ],
                    ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: Text(l10n(dialog).cancel),
                ),
                FilledButton(
                  key: const ValueKey('board-motor-confirm'),
                  onPressed: promotion == null || replaced
                      ? () => Navigator.pop(dialog, 'confirm')
                      : null,
                  child: Text(l10n(dialog).continueAction),
                ),
                if (promotion != null)
                  TextButton(
                    key: const ValueKey('board-promotion-phone'),
                    onPressed: () => Navigator.pop(dialog, 'app'),
                    child: Text(l10n(dialog).playInApp),
                  ),
              ],
            ),
          );
        },
      );
      return confirmed;
    } finally {
      if (mounted && identical(_boardDialogContext, opened)) {
        _boardDialogContext = null;
      }
    }
  }

  void _cancelBoardDialog() {
    final dialog = _boardDialogContext;
    _boardDialogContext = null;
    if (dialog != null && dialog.mounted) {
      final route = ModalRoute.of(dialog);
      if (route != null && route.isCurrent) {
        Navigator.of(dialog).pop();
      } else if (route != null) {
        Navigator.of(dialog).removeRoute(route);
      }
    }
  }
}
