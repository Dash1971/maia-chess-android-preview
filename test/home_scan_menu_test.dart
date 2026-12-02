import 'dart:io';
import 'dart:async';

import 'package:chessground/chessground.dart' as cg;
import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/l10n/app_localizations.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DelayedAnalysisRepository extends SessionRepository {
  DelayedAnalysisRepository(super.directory);
  final ready = Completer<void>();
  bool requested = false;

  @override
  Future<void> startNew({DateTime? gameStartedAt}) {
    requested = true;
    return ready.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const placement = '6r1/3k4/8/3KP3/8/8/7R/8';
  final preview = Uint8List.fromList(
    File('third_party/chessground/assets/piece_sets/cburnett/wK.webp')
        .readAsBytesSync(),
  );
  final picks = <bool>[];
  final discarded = <String>[];
  bool cancelImage = false, failReading = false, whiteAtBottom = true;
  String? clipboard;
  Completer<Map<String, Object>>? pendingReading;
  var nativeBusy = false;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    picks.clear();
    discarded.clear();
    cancelImage = false;
    failReading = false;
    whiteAtBottom = true;
    clipboard = null;
    pendingReading = null;
    nativeBusy = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(maiaEngineChannel, (call) async {
      if (call.method == 'pickBoardScanImage') {
        if (nativeBusy) throw PlatformException(code: 'scan_busy');
        picks.add(call.arguments['camera'] as bool);
        return cancelImage ? null : {'token': 'home-image', 'preview': preview};
      }
      if (call.method == 'recognizeBoardScanImage') {
        final pending = pendingReading;
        if (pending != null) {
          nativeBusy = true;
          try {
            return await pending.future;
          } finally {
            nativeBusy = false;
          }
        }
        if (failReading) throw PlatformException(code: 'scan_no_board');
        return {'placement': placement, 'whiteAtBottom': whiteAtBottom};
      }
      if (call.method == 'discardBoardScanImage') {
        discarded.add(call.arguments['token'] as String);
      }
      return null;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = call.arguments['text'] as String;
      }
      return null;
    });
  });

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(maiaEngineChannel, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> mount(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double scale = 1,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const GamePage(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openScanner(WidgetTester tester) async {
    final scan = find.byKey(const ValueKey('home-scan-board'));
    await tester.ensureVisible(scan);
    await tester.tap(scan);
    await tester.pumpAndSettle();
  }

  for (final size in [
    const Size(320, 640),
    const Size(360, 720),
    const Size(844, 390),
    const Size(1024, 768),
  ]) {
    testWidgets(
      'Home shortcuts are direct and Bluetooth stays bottom right at $size',
      (tester) async {
        await mount(tester, size: size);
        final board = find.byKey(const ValueKey('home-board-button'));
        final settings = find.byKey(const ValueKey('home-settings-button'));
        for (final action in [board, settings]) {
          expect(action.hitTestable(), findsOneWidget);
          expect(tester.getSize(action).shortestSide, greaterThanOrEqualTo(56));
        }
        expect(tester.getCenter(board).dx, greaterThan(size.width * .8));
        expect(tester.getCenter(board).dy, greaterThan(size.height - 80));
        for (final name in ['home-scan-board', 'home-endgame-drills']) {
          final action = find.byKey(ValueKey(name));
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          expect(action.hitTestable(), findsOneWidget);
          expect(tester.getSize(action).height, greaterThanOrEqualTo(56));
        }
        expect(find.byKey(const ValueKey('home-tools-menu')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Cancel source selection preserves the active game', (
    tester,
  ) async {
    await mount(tester);
    await ActiveSessionStore.save({
      'type': 'game',
      'pgn': AnalysisSession.start().pgn,
      'recentState': 'incomplete',
    });
    final before = await ActiveSessionStore.load();
    await openScanner(tester);
    expect(find.text('Take a photo'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(BoardEditorPage), findsNothing);
    expect(await ActiveSessionStore.load(), before);
    expect(picks, isEmpty);
  });

  testWidgets('Cancel external picker returns Home without replacing a game', (
    tester,
  ) async {
    await mount(tester);
    await ActiveSessionStore.save({
      'type': 'game',
      'pgn': AnalysisSession.start().pgn,
    });
    final before = await ActiveSessionStore.load();
    cancelImage = true;
    await openScanner(tester);
    await tester.tap(find.text('Choose a photo'));
    await tester.pumpAndSettle();
    expect(find.byType(BoardEditorPage), findsNothing);
    expect(await ActiveSessionStore.load(), before);
    expect(picks, [false]);
    expect(discarded, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Back during analysis preparation cannot reopen a dismissed editor',
    (tester) async {
      await mount(tester);
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('maia-editor-start-'),
      ))!;
      final delayed = DelayedAnalysisRepository(dir);
      ActiveSessionStore.setTestRepository(delayed);
      addTearDown(() async {
        ActiveSessionStore.setTestRepository(null);
        if (!delayed.ready.isCompleted) delayed.ready.complete();
        await dir.delete(recursive: true);
      });
      await openScanner(tester);
      await tester.tap(find.text('Choose a photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('editor-analyze')));
      await tester.pump();
      expect(delayed.requested, isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BoardEditorPage), findsNothing);
      delayed.ready.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AnalysisBoardPage), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final whiteView in [true, false]) {
    for (final camera in [true, false]) {
      testWidgets(
        'Home scan preserves view through analysis (camera=$camera white=$whiteView)',
        (tester) async {
          await mount(tester);
          whiteAtBottom = whiteView;
          await openScanner(tester);
          await tester.tap(
            find.text(camera ? 'Take a photo' : 'Choose a photo'),
          );
          await tester.pumpAndSettle();
          expect(picks, [camera]);
          expect(discarded, ['home-image']);
          expect(find.byType(BoardEditorPage), findsOneWidget);
          await tester.tap(find.byKey(const ValueKey('editor-share')));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Copy FEN'));
          await tester.pumpAndSettle();
          expect(clipboard, '$placement w - - 0 1');
          ScaffoldMessenger.of(tester.element(find.byType(BoardEditorPage)))
              .removeCurrentSnackBar();
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<BoardEditorPage>(find.byType(BoardEditorPage))
                .onContinue,
            isNotNull,
          );
          await tester.tap(find.byKey(const ValueKey('editor-analyze')));
          await tester.pumpAndSettle();
          expect(
            find.byType(AnalysisBoardPage),
            findsOneWidget,
            reason: tester
                .widgetList<Text>(find.byType(Text))
                .map((widget) => widget.data)
                .join(' | '),
          );
          expect(
            tester
                .widget<AnalysisBoardPage>(find.byType(AnalysisBoardPage))
                .initialSession
                .positions
                .first,
            '$placement w - - 0 1',
          );
          expect(
            tester
                .widget<AnalysisBoardPage>(find.byType(AnalysisBoardPage))
                .initialFlipped,
            !whiteView,
          );
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.byType(BoardEditorPage), findsOneWidget);
          final editor = tester.widget<cg.ChessboardEditor>(
            find.byType(cg.ChessboardEditor),
          );
          expect(cg.writeFen(editor.pieces), placement);
          expect(editor.orientation, whiteView ? dc.Side.white : dc.Side.black);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.byType(BoardEditorPage), findsNothing);
          expect(await ActiveSessionStore.load(), isNull);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'Back to Home and re-entry reports the previous scan as busy, then retries',
    (tester) async {
      await mount(tester);
      final pending = Completer<Map<String, Object>>();
      pendingReading = pending;
      await openScanner(tester);
      await tester.tap(find.text('Choose a photo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(nativeBusy, isTrue);
      await tester.binding.handlePopRoute(); // Reading dialog.
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute(); // Editor.
      await tester.pumpAndSettle();
      expect(find.byType(BoardEditorPage), findsNothing);
      await openScanner(tester);
      await tester.tap(find.text('Choose a photo'));
      await tester.pumpAndSettle();
      expect(
        find.text('Finishing the previous scan. Try again shortly.'),
        findsOneWidget,
      );
      expect(
        find.text('Could not read the board from this photo.'),
        findsNothing,
      );
      expect(picks, [false]); // No second photo was picked.
      pending.complete({'placement': placement, 'whiteAtBottom': true});
      pendingReading = null;
      await tester.pumpAndSettle();
      expect(
        find.byType(BoardEditorPage),
        findsOneWidget,
      ); // Old job cannot pop the new editor.
      ScaffoldMessenger.of(tester.element(find.byType(BoardEditorPage)))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('editor-camera')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      expect(picks, [false, true]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Home scan failure leaves an editor that can retry', (
    tester,
  ) async {
    await mount(tester);
    failReading = true;
    await openScanner(tester);
    await tester.tap(find.text('Choose a photo'));
    await tester.pumpAndSettle();
    expect(find.byType(BoardEditorPage), findsOneWidget);
    expect(
      find.text('No complete board found. Try another photo.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('scan-error-close')));
    await tester.pumpAndSettle();
    failReading = false;
    await tester.tap(find.byKey(const ValueKey('editor-camera')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take a photo'));
    await tester.pumpAndSettle();
    expect(picks, [false, true]);
    expect(discarded, ['home-image', 'home-image']);
    expect(tester.takeException(), isNull);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('Localized Home scan menu fits large text in $locale', (
      tester,
    ) async {
      await mount(tester, size: const Size(360, 800), scale: 2, locale: locale);
      await tester.ensureVisible(find.byKey(const ValueKey('home-scan-board')));
      await tester.pumpAndSettle();
      final strings = lookupAppLocalizations(locale);
      expect(find.text(strings.scanBoard), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
