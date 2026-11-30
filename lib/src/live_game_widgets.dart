part of '../main.dart';

/// Common presentation for regular play and drills. Owners supply game state.
class LiveMoveStrip extends StatelessWidget {
  const LiveMoveStrip({
    required this.moves,
    required this.rootFen,
    required this.displayPly,
    required this.scrollController,
    this.isViewingLivePosition = true,
    this.moveKey,
    super.key,
  });
  final List<String> moves;
  final String rootFen;
  final int displayPly;
  final ScrollController scrollController;
  final bool isViewingLivePosition;
  final Key Function(int)? moveKey;
  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var index = 0; index < moves.length; index++) {
      final selected = index == displayPly - 1;
      final root = rootFen.split(' ');
      final absolute =
          ((int.tryParse(root[5]) ?? 1) - 1) * 2 +
          (root[1] == 'b' ? 1 : 0) +
          index;
      if (index == 0 || absolute.isEven) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(left: 10, right: 4),
            child: Text(
              '${absolute ~/ 2 + 1}${absolute.isOdd ? '...' : '.'}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        );
      }
      children.add(
        AnimatedContainer(
          key: moveKey?.call(index),
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            color: selected
                ? Theme.of(context).colorScheme.primaryContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            moves[index],
            style: TextStyle(
              color: selected
                  ? Theme.of(context).colorScheme.onPrimaryContainer
                  : null,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }
    return Container(
      key: const ValueKey('live-move-strip'),
      height: 40,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(4),
      ),
      alignment: Alignment.centerLeft,
      child: moves.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                l10n(context).gameReady,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            )
          : Row(
              children: [
                if (!isViewingLivePosition)
                  Container(
                    key: const ValueKey('game-history-indicator'),
                    height: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(4),
                      ),
                    ),
                    child: Text(
                      displayPly == 0
                          ? l10n(context).start
                          : l10n(context).history,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                Expanded(
                  child: SingleChildScrollView(
                    key: const ValueKey('live-move-scroll'),
                    controller: scrollController,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(right: 12),
                    child: Row(children: children),
                  ),
                ),
              ],
            ),
    );
  }
}

double livePlayerRowHeight(BuildContext context, {required bool timed}) => max(
  timed ? 44.0 : 24.0,
  MediaQuery.textScalerOf(context).scale(timed ? 20 : 14) + 16,
);

class LivePlayerRow extends StatelessWidget {
  const LivePlayerRow({
    required this.label,
    required this.fen,
    required this.side,
    this.clock,
    super.key,
  });
  final String label, fen;
  final chess.Color side;
  final Widget? clock;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: livePlayerRowHeight(context, timed: clock != null),
    child: LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: MaterialDifference(fen: fen, side: side),
                  ),
                ),
              ],
            ),
          ),
          if (clock != null)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: max(48, constraints.maxWidth - 88),
              ),
              child: clock,
            ),
        ],
      ),
    ),
  );
}

class LiveClockTile extends StatelessWidget {
  const LiveClockTile({
    required this.milliseconds,
    required this.active,
    this.textKey,
    super.key,
  });
  final int? milliseconds;
  final bool active;
  final Key? textKey;

  @override
  Widget build(BuildContext context) {
    final urgent = milliseconds != null && milliseconds! < 10000;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: active ? const Color(0xfff0f0f0) : const Color(0xff343735),
        borderRadius: BorderRadius.circular(6),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          milliseconds == null ? '—' : formatLiveClock(context, milliseconds!),
          key: textKey,
          style: TextStyle(
            color: urgent
                ? Colors.redAccent
                : active
                ? Colors.black
                : Colors.white70,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

String formatLiveClock(BuildContext context, int milliseconds) {
  final safe = max(0, milliseconds);
  final minutes = safe ~/ 60000;
  final seconds = (safe % 60000) ~/ 1000;
  if (safe < 10000) {
    final tenths = (safe % 1000) ~/ 100;
    final decimalSeparator = NumberFormat.decimalPattern(
      l10n(context).localeName,
    ).symbols.DECIMAL_SEP;
    return '$minutes:${seconds.toString().padLeft(2, '0')}$decimalSeparator$tenths';
  }
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

class LiveGameSidePanel extends StatelessWidget {
  const LiveGameSidePanel({
    required this.rowHeight,
    required this.minimumMiddle,
    required this.header,
    required this.top,
    required this.middle,
    required this.bottom,
    required this.footer,
    this.middleFirstInCompact = false,
    super.key,
  });
  final double rowHeight;
  final double minimumMiddle;
  final Widget header, top, middle, bottom, footer;
  final bool middleFirstInCompact;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, panel) {
      if (panel.maxHeight < 56 + rowHeight * 2 + 56 + minimumMiddle) {
        return SingleChildScrollView(
          child: Column(
            children: [
              header,
              if (middleFirstInCompact) middle,
              top,
              if (!middleFirstInCompact) middle,
              bottom,
              footer,
            ],
          ),
        );
      }
      return Column(
        children: [
          header,
          top,
          Expanded(child: SingleChildScrollView(child: middle)),
          bottom,
          footer,
        ],
      );
    },
  );
}

void scrollLiveMovesToEnd(ScrollController controller, bool Function() active) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!active() || !controller.hasClients) return;
    controller.animateTo(
      controller.position.maxScrollExtent,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
    );
  });
}
