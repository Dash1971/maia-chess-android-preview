import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'pump_io.dart';

/// Exact default WidgetTester operations, followed by the default settle.
extension WidgetActions on WidgetTester {
  /// Open a saved game through the same explicit Home/Recent flow as users.
  Future<void> openRecentGame({String? id}) async {
    final recent = find.byKey(const ValueKey('home-recent-games'));
    await ensureVisible(recent);
    await tapAndSettle(recent);
    final row = id == null
        ? find.byWidgetPredicate((widget) {
            final key = widget.key;
            return key is ValueKey<String> &&
                key.value.startsWith('recent-game-');
          }).first
        : find.byKey(ValueKey('recent-game-$id'));
    await pumpUntil(
      this,
      () => row.evaluate().isNotEmpty,
      reason: 'Recent games did not finish loading',
    );
    await ensureVisible(row);
    await tapAndSettle(row);
  }

  Future<void> tapAndSettle(FinderBase<Element> target) async {
    await tap(target);
    await pumpAndSettle();
  }

  Future<void> pumpWidgetAndSettle(Widget widget) async {
    await pumpWidget(widget);
    await pumpAndSettle();
  }
}
