import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/l10n/app_localizations.dart';
import 'package:maia_chess/main.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/widget_actions.dart';

class _RecoveredRepository extends SessionRepository {
  _RecoveredRepository() : super(Directory('/unused-recovery-layout-fixture'));

  @override
  Future<bool> hasCheckpoint() async => false;

  @override
  Future<void> prepareHome() async => throw const SavedTreeConversionException(
    FormatException('Unconvertible fixture'),
    recovered: true,
  );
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
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(maiaEngineChannel, (call) async {
          return null;
        });
        await tester.binding.setSurfaceSize(size);
        addTearDown(() async {
          ActiveSessionStore.setTestRepository(null);
          messenger.setMockMethodCallHandler(maiaEngineChannel, null);
          await tester.binding.setSurfaceSize(null);
        });
        await tester.pumpWidgetAndSettle(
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
        expect(tester.takeException(), isNull);
        final strings = AppLocalizations.of(
          tester.element(find.byType(GamePage)),
        )!;
        expect(find.text(strings.savedPositionRecoveryLimited), findsOneWidget);
        expect(find.text(strings.invalidPosition), findsNothing);
        await tester.tapAndSettle(
          find.byTooltip(
            MaterialLocalizations.of(tester.element(find.byType(GamePage)))
                .closeButtonTooltip,
          ),
        );
        expect(find.text(strings.savedPositionRecoveryLimited), findsNothing);
        for (final key in ['home-start-game', 'home-analysis-board']) {
          final action = find.byKey(ValueKey(key));
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          expect(action.hitTestable(), findsOneWidget);
          expect(tester.widget<ButtonStyleButton>(action).onPressed, isNotNull);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidgetAndSettle(const SizedBox.shrink());
      });
    }
  }
}
