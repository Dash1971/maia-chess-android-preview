import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';

final _games = [
  for (var i = 0; i < 20; i++)
    RecentSession('row-$i', DateTime.utc(2030), {
      'type': 'game',
      'recentState': i >= 4 && i < 8 ? 'incomplete' : 'completed',
      'elo': 1600,
      'playerIsWhite': i < 4 || i >= 8,
      'pgn':
          '[Date "2026.10.${i < 4
              ? '26'
              : i < 8
              ? '25'
              : '23'}"]\n'
          '[Result "${i >= 4 && i < 8
              ? '*'
              : i >= 8
              ? '1-0'
              : '0-1'}"]',
    }),
  RecentSession('imported', DateTime.utc(2030), {
    'type': 'game',
    'importedPgn': true,
    'importedWhite': 'Carlsen',
    'importedBlack': 'Nepomniachtchi',
    'importedResult': '1-0',
    'pgn': '[Date "2021.12.03"]\n[Result "1-0"]',
  }),
  RecentSession('drill', DateTime.utc(2030), {
    'type': 'game',
    'drillAttemptId': 'drill-kqk-1',
    'recentState': 'completed',
    'elo': 1600,
    'playerIsWhite': true,
    'pgn': '[Date "2026.10.22"]\n[Result "1-0"]',
  }),
];

RecentSession _played(
  String id,
  String date,
  String result, {
  bool white = true,
  int elo = 1500,
  bool drill = false,
}) => RecentSession(id, DateTime.utc(2030), {
  'type': 'game',
  'recentState': result == '*' ? 'incomplete' : 'completed',
  'elo': elo,
  'playerIsWhite': white,
  'drillAttemptId': ?(drill ? 'drill-1-1' : null),
  'pgn': '[Date "$date"]\n[Result "$result"]',
});

/// A realistic mix, like the owner-approved mockup, for the captured screen.
final _showcase = [
  _played('a', '2026.12.08', '1-0'),
  _played('b', '2026.12.08', '0-1', white: false, elo: 1600, drill: true),
  _played('c', '2026.12.08', '*', white: false, elo: 1700),
  _played('d', '2026.12.07', '1-0', white: false, elo: 1700),
  _played('e', '2026.12.06', '1/2-1/2'),
  RecentSession('f', DateTime.utc(2030), {
    'type': 'game',
    'importedPgn': true,
    'importedWhite': 'Carlsen',
    'importedBlack': 'Nepomniachtchi',
    'importedResult': '1-0',
    'pgn': '[Date "2021.12.03"]\n[Result "1-0"]',
  }),
  _played('g', '2026.12.04', '1-0', elo: 1600, drill: true),
  _played('h', '2026.12.03', '0-1', white: false, elo: 1100),
  _played('i', '2026.12.02', '0-1', elo: 1900),
  _played('j', '2026.12.01', '1/2-1/2', white: false),
];

void main() {
  final font = Platform.environment['MAIA_REPORT_FONT'];
  setUpAll(() async {
    if (font != null) {
      final roboto = FontLoader('Roboto');
      for (final weight in ['Regular', 'Medium', 'Bold']) {
        final file = File(font.replaceFirst('Regular', weight));
        if (file.existsSync()) {
          roboto.addFont(file.readAsBytes().then(ByteData.sublistView));
        }
      }
      await roboto.load();
      await (FontLoader(
        'LichessIcons',
      )..addFont(rootBundle.load('assets/fonts/LichessIcons.ttf'))).load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    }
  });

  Future<void> show(
    WidgetTester tester, {
    double width = 600,
    double scale = 1,
    List<RecentSession>? games,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(
            const AppAppearance(),
            Platform.environment['MAIA_LAYOUT_LIGHT'] == null
                ? Brightness.dark
                : Brightness.light,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        RecentGamesPage(loadGames: () async => games ?? _games),
                  ),
                ),
                child: const Text('Home'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
  }

  testWidgets('rows follow Lichess: icon, title, date and colored result', (
    tester,
  ) async {
    await show(tester);
    ListTile tile(String id) =>
        tester.widget<ListTile>(find.byKey(ValueKey('recent-game-$id')));
    Text trailing(String id) => tester.widget<Text>(
      find.descendant(
        of: find.byWidget(tile(id).trailing!),
        matching: find.byType(Text),
      ),
    );

    expect(find.byKey(const ValueKey('recent-table-header')), findsNothing);
    expect((tile('row-0').leading! as Icon).icon, Icons.schedule);
    // The result box shows your side.
    expect((tile('row-0').title! as Text).data, 'vs Maia 1600');
    for (final (row, side) in [
      ('row-0', 'recent-side-white'),
      ('row-4', 'recent-side-black'),
    ]) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey('recent-game-$row')),
          matching: find.byKey(ValueKey(side)),
        ),
        findsOneWidget,
      );
    }
    expect((tile('row-0').subtitle! as Text).data, 'Oct 26, 2026');
    expect(trailing('row-0').data, '0-1');
    expect(
      trailing('row-0').style?.color,
      RecentGameOutcome.loss.colorFor(Brightness.light),
    );
    expect(trailing('row-0').semanticsLabel, 'White, Loss (0-1)');
    expect(
      trailing('row-8').style?.color,
      RecentGameOutcome.win.colorFor(Brightness.light),
    );

    // An unfinished game: a pause icon in the result box.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('recent-game-row-4')),
        matching: find.byIcon(Icons.pause),
      ),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('recent-game-drill')),
      300,
    );
    expect((tile('imported').leading! as Icon).icon, Icons.upload);
    expect((tile('imported').subtitle! as Text).data, 'Imported · Dec 3, 2021');
    expect(trailing('imported').data, '1-0');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('recent-game-drill')),
        matching: find.byKey(const ValueKey('recent-drill-icon')),
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.delete_outline), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final predictive in [false, true]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'Back cancels selection before leaving: predictive=$predictive scale=$scale',
        (tester) async {
          await show(tester, width: 393, scale: scale);
          await tester.longPress(
            find.byKey(const ValueKey('recent-game-row-0')),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('delete-selected-games')),
            findsOneWidget,
          );
          if (predictive) {
            for (final method in ['startBackGesture', 'commitBackGesture']) {
              await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
                'flutter/backgesture',
                const StandardMethodCodec().encodeMethodCall(
                  MethodCall(
                    method,
                    method == 'startBackGesture'
                        ? <String, dynamic>{
                            'touchOffset': <double>[0, 300],
                            'progress': 0.0,
                            'swipeEdge': 0,
                          }
                        : null,
                  ),
                ),
                (_) {},
              );
            }
          } else {
            await tester.binding.handlePopRoute();
          }
          await tester.pumpAndSettle();
          expect(find.byType(RecentGamesPage), findsOneWidget);
          expect(
            find.byKey(const ValueKey('delete-selected-games')),
            findsNothing,
          );
          expect(find.byType(Checkbox), findsNothing);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.text('Home'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  if (font != null) {
    testWidgets('Pixel 6a width fits results and captures the real layout', (
      tester,
    ) async {
      await show(tester, width: 393, games: _showcase);
      // Every result box is the same size.
      final boxes = [
        for (final id in ['a', 'b', 'c', 'e'])
          tester.getSize(
            find.descendant(
              of: find.byKey(ValueKey('recent-game-$id')),
              matching: find.byWidgetPredicate(
                (w) =>
                    w.key == const ValueKey('recent-side-white') ||
                    w.key == const ValueKey('recent-side-black'),
              ),
            ),
          ),
      ];
      expect(boxes.toSet(), hasLength(1));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('recent-game-c')),
          matching: find.byIcon(Icons.pause),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      final output = Platform.environment['MAIA_LAYOUT_CAPTURE'];
      if (output != null) {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byType(RepaintBoundary).first,
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(output).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    });
  }
}
