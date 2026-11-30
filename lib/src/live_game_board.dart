part of '../main.dart';

/// The live game's board interaction, shared by normal games and drills.
/// The owner commits legal moves and owns clocks, persistence and game results.
class LiveGameBoardInteraction {
  LiveGameBoardInteraction({
    required this.board,
    required this.premoves,
    required this.data,
    required this.fen,
    required this.side,
    required this.multiple,
    required this.enabled,
    required this.canQueue,
    required this.canPlay,
    required this.changed,
    required this.onLimit,
  }) {
    board.premoveNotifier.addListener(_onPremoveChanged);
  }

  final cg.ChessboardController board;
  final PremoveSequence premoves;
  final cg.GameData Function() data;
  final String Function() fen;
  final dc.Side Function() side;
  final bool Function() multiple, enabled, canQueue, canPlay;
  final VoidCallback changed, onLimit;
  bool _changing = false, _scheduled = false, _disposed = false;

  bool get showPlan =>
      multiple() && enabled() && !premoves.isEmpty && canQueue();
  bool get hasPending => multiple() ? !premoves.isEmpty : board.premove != null;
  // Resolve queued moves before publishing an opponent reply. Otherwise the
  // projected pieces animate back to the real position and out to the plan.
  bool get deferReplyUpdate => multiple() && enabled() && canPlay();

  void _clearNative() {
    _changing = true;
    board.premove = null;
    _changing = false;
  }

  void clear() {
    premoves.clear();
    _clearNative();
  }

  void cancel() {
    clear();
    changed();
    board.updatePosition(data(), animate: false);
  }

  void _onPremoveChanged() {
    // Single premoves stay in Chessground, including its native highlights.
    if (_changing || !multiple()) return;
    final move = board.premove;
    if (move is! dc.NormalMove) return;
    if (enabled() && canQueue()) {
      if (premoves.length == PremoveSequence.maximumLength) onLimit();
      premoves.add(fen(), side(), move);
    }
    _clearNative();
    // Let Chessground finish the gesture before replacing the visual position.
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      if (_disposed) return;
      changed();
      board.updatePosition(data(), animate: false);
    });
  }

  chess.Move? takeLegalPremove(
    chess.Chess game, {
    required VoidCallback onInvalid,
  }) {
    if (!enabled()) {
      clear();
      return null;
    }
    final move = multiple() ? premoves.takeNext() : board.premove;
    _clearNative();
    if (move is! dc.NormalMove || !canPlay()) {
      clear();
      return null;
    }
    final piece = dc.Setup.parseFen(fen()).board.pieceAt(move.from);
    final normalized = piece == null
        ? move
        : PremoveSequence.normalize(piece, move);
    final chosen = game
        .generate_moves()
        .where((candidate) => MaiaEncoding.uci(candidate) == normalized.uci)
        .firstOrNull;
    if (chosen == null) {
      clear();
      onInvalid();
    }
    return chosen;
  }

  void dispose() {
    _disposed = true;
    board.premoveNotifier.removeListener(_onPremoveChanged);
  }
}

/// Same premove clock rule in games and drills: optional 100 ms charge.
int moveClockRemaining({
  required int baseMillis,
  required int liveMillis,
  required bool premove,
  required bool penalty,
}) => premove && penalty ? baseMillis - 100 : liveMillis;

class LiveGameBoard extends StatelessWidget {
  const LiveGameBoard({
    required this.size,
    required this.orientation,
    required this.interaction,
    required this.onMove,
    this.boardKey,
    super.key,
  });
  final double size;
  final dc.Side orientation;
  final LiveGameBoardInteraction interaction;
  final void Function(dc.Move, {bool? viaDragAndDrop}) onMove;
  final Key? boardKey;

  @override
  Widget build(BuildContext context) {
    final settings = boardPreferencesOf(context).interactiveSettings;
    return Stack(
      children: [
        cg.Chessboard(
          key: boardKey,
          size: size,
          orientation: orientation,
          controller: interaction.board,
          onMove: onMove,
          settings: settings.copyWith(enablePremoves: interaction.enabled()),
        ),
        if (interaction.showPlan)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: PremoveHighlights(
                  interaction.premoves.destinations,
                  orientation,
                  settings.colorScheme.validPremoves,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class LivePremoveStrip extends StatelessWidget {
  const LivePremoveStrip({
    required this.premoves,
    required this.onCancel,
    super.key,
  });
  final PremoveSequence premoves;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: premoves.isEmpty
        ? null
        : Row(
            key: const ValueKey('premove-queue'),
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Text(
                    l10n(context).premovesList(
                      premoves.moves.indexed
                          .map(
                            (entry) =>
                                '${entry.$1 + 1}. ${entry.$2.from.name}–${entry.$2.to.name}${entry.$2.promotion?.uppercaseLetter ?? ''}',
                          )
                          .join('  '),
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('cancel-premoves'),
                tooltip: l10n(context).cancelPremoves,
                onPressed: onCancel,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
  );
}

cg.GameData liveGameBoardData({
  required String fen,
  required dc.Side side,
  required bool interactive,
  required PremoveSequence premoves,
  required bool showPlan,
  dc.Move? lastMove,
}) {
  final position = dc.Chess.fromSetup(dc.Setup.parseFen(fen));
  return cg.GameData(
    fen: showPlan ? premoves.project(fen, side) : fen,
    playerSide: !interactive
        ? cg.PlayerSide.none
        : side == dc.Side.white
        ? cg.PlayerSide.white
        : cg.PlayerSide.black,
    sideToMove: position.turn,
    validMoves: dc.makeLegalMoves(position),
    kingSquareInCheck: position.isCheck
        ? position.board.kingOf(position.turn)
        : null,
    lastMove: lastMove,
  );
}
