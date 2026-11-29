import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:maia_chess/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'endgame_drill_controller_test.dart'
    show MemoryDrillStore, ManualWatch, policy;

// Opt-in, host-only renders of actual widgets, not an Android screenshot claim.
void main() {
  testWidgets('capture reviewed phone and tablet drill screens', (
    tester,
  ) async {
    const capture = bool.fromEnvironment('CAPTURE_DRILL_UI');
    if (!capture) return;
    final root = const String.fromEnvironment('FLUTTER_ROOT');
    await tester.runAsync(() async {
      final font = FontLoader('Roboto');
      for (final weight in ['Regular']) {
        font.addFont(
          Future.value(
            ByteData.sublistView(
              File(
                '$root/bin/cache/artifacts/material_fonts/Roboto-$weight.ttf',
              ).readAsBytesSync(),
            ),
          ),
        );
      }
      await font.load();
      final icons = FontLoader('MaterialIcons')
        ..addFont(
          Future.value(
            ByteData.sublistView(
              File(
                '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
              ).readAsBytesSync(),
            ),
          ),
        );
      await icons.load();
    });
    final output = Directory('docs/images/endgame-drills')
      ..createSync(recursive: true);
    for (final size in [const Size(390, 844), const Size(1024, 768)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      SharedPreferences.setMockInitialValues({});
      final c = EndgameDrillController(
        store: MemoryDrillStore(),
        positions: EndgamePositions(random: Random(285)),
        clockFactory: ManualWatch.new,
        evaluator: (_, _) async => policy(),
      );
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xff548c5a),
                brightness: Brightness.dark,
              ),
              fontFamily: 'Roboto',
            ),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: EndgameDrillsPage(controller: c),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> save(String name) async {
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File('${output.path}/$name.png')
              .writeAsBytesSync(data!.buffer.asUint8List());
          image.dispose();
        });
      }

      if (size.width < 500) await save('phone-setup');
      if (size.width > 500) {
        tester
            .widget<DropdownButtonFormField<EndgameKind>>(
              find.byType(DropdownButtonFormField<EndgameKind>),
            )
            .onChanged!(EndgameKind.lucena);
        await tester.pump();
      }
      await tester.tap(find.byKey(const ValueKey('start-drill')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await save(size.width < 500 ? 'phone-playing' : 'tablet-playing');
      if (size.width < 500) {
        await tester.tap(find.byKey(const ValueKey('drill-menu')));
        await tester.pumpAndSettle();
        await save('phone-menu');
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      c.dispose();
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
