import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/l10n/app_localizations.dart';
import 'package:maia_chess/main.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecoveredRepository extends SessionRepository {
  _RecoveredRepository() : super(Directory('/unused-recovery-layout-fixture'));

  @override
  Future<Map<String, dynamic>?> load() async =>
      throw const SavedTreeConversionException(
        FormatException('Unconvertible fixture'),
        recoveryId: 'verified-layout-fixture',
      );

  @override
  Future<bool> hasRecoveryFiles() async => true;
}

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    for (final size in [const Size(320, 640), const Size(640, 320)]) {
      testWidgets('recovered warning ${locale.languageCode} $size at 200%', (
        tester,
      ) async {
        SharedPreferences.setMockInitialValues({});
        PackageInfo.setMockInitialValues(
          appName: 'Test',
          packageName: 'test.maia',
          version: 'test',
          buildNumber: '1',
          buildSignature: '',
        );
        ActiveSessionStore.setTestRepository(_RecoveredRepository());
        var exports = 0;
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(maiaEngineChannel, (call) async {
          if (call.method == 'saveRecoveryFiles') exports++;
          return null; // Canceled document picker; originals remain untouched.
        });
        await tester.binding.setSurfaceSize(size);
        addTearDown(() async {
          ActiveSessionStore.setTestRepository(null);
          messenger.setMockMethodCallHandler(maiaEngineChannel, null);
          await tester.binding.setSurfaceSize(null);
        });
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(size: size, textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const GamePage(),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final strings = AppLocalizations.of(
          tester.element(find.byType(GamePage)),
        )!;
        expect(find.text(strings.savedGameRecoveryPreserved), findsOneWidget);
        for (final key in ['home-start-game', 'home-analysis-board']) {
          final action = find.byKey(ValueKey(key));
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          expect(action.hitTestable(), findsOneWidget);
          expect(tester.widget<ButtonStyleButton>(action).onPressed, isNotNull);
        }
        final export = find.text(strings.exportRecoveryFiles);
        await tester.ensureVisible(export);
        await tester.tap(export);
        await tester.pumpAndSettle();
        expect(exports, 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
    }
  }
}
