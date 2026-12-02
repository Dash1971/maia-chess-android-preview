import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecoveryRepository extends SessionRepository {
  RecoveryRepository(this.available)
    : super(Directory('/unused-test-recovery'));
  final bool available;
  @override
  Future<Map<String, dynamic>?> load() async => null;
  @override
  Future<bool> hasCheckpoint() async => true;
  @override
  Future<bool> hasRecoveryFiles() async => available;
}

void main() {
  for (final available in [false, true]) {
    testWidgets(
      'recovery export is explicit and discoverable, available=$available',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        ActiveSessionStore.setTestRepository(RecoveryRepository(available));
        var exports = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(maiaEngineChannel, (call) async {
              if (call.method == 'saveRecoveryFiles') exports++;
              return null; // Canceling the picker is not an error or a deletion.
            });
        addTearDown(() {
          ActiveSessionStore.setTestRepository(null);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(maiaEngineChannel, null);
        });
        await tester.pumpWidget(const MaterialApp(home: GamePage()));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('home-settings-button')));
        await tester.pumpAndSettle();
        final button = find.byKey(const ValueKey('export-recovery-files'));
        expect(button, available ? findsOneWidget : findsNothing);
        expect(exports, 0);
        if (available) {
          await tester.ensureVisible(button);
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(exports, 1);
          expect(button, findsOneWidget);
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }
}
