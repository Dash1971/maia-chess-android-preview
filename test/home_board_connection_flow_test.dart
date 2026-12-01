import 'dart:async';
import 'dart:typed_data';

import 'package:chess/chess.dart' as chess;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/l10n/app_localizations.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'board_connection_widget_test.dart' show DiscoveryBoard;
import 'fixtures/home_board_setup.dart';

void main() {
  testWidgets('missing remembered board can be replaced through discovery', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const methods = MethodChannel('maia_chess/chessnut');
    const events = MethodChannel('maia_chess/chessnut/events');
    const codec = StandardMethodCodec();
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      return null;
    });
    messenger.setMockMethodCallHandler(events, (_) async => null);
    addTearDown(() {
      messenger.setMockMethodCallHandler(methods, null);
      messenger.setMockMethodCallHandler(events, null);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(
          electronicBoardTransport: ChessnutPlatformTransport.instance,
          maiaEvaluator: (_, _) async => Float32List(4352),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await openHomeBoardSetup(tester);
    Future<void> tap(String key) async {
      final target = find.byKey(ValueKey(key));
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<void> emit(Map<String, Object?> event) async {
      final delivered = Completer<void>();
      messenger.handlePlatformMessage(
        events.name,
        codec.encodeSuccessEnvelope(event),
        (_) => delivered.complete(),
      );
      await delivered.future;
      await tester.pumpAndSettle();
    }

    await tap('chessnut-connect-button');
    expect(calls.where((c) => c.method == 'connect').single.arguments, isNull);
    expect(calls.where((c) => c.method == 'discover'), isEmpty);
    // Native Connect may try its remembered board without publishing candidates.
    for (final state in ['connecting', 'error']) {
      await emit({
        'type': 'status',
        'state': state,
        'boardKind': 'chessnut',
        'boardId': 'remembered-but-absent',
        'connectionSession': 'old-board-attempt',
      });
      expect(
        find.byKey(const ValueKey('choose-another-board')),
        findsOneWidget,
      );
    }
    await tap('choose-another-board');
    expect(calls.where((c) => c.method == 'discover'), hasLength(1));
    expect(calls.where((c) => c.method == 'connect'), hasLength(1));
    await emit({
      'type': 'candidates',
      'candidates': [
        {'id': 'replacement', 'name': 'Chessnut Air', 'kind': 'chessnut'},
      ],
    });
    await tap('board-candidate-replacement');
    expect(calls.where((c) => c.method == 'selectBoard').single.arguments, {
      'candidateId': 'replacement',
    });
    expect(tester.takeException(), isNull);
    await closeHomeBoardSetup(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  for (final size in [
    const Size(390, 844),
    const Size(844, 390),
    const Size(1024, 768),
  ]) {
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('Home board connection flow: $size $locale at 200% text', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({
          maiaTimePresetPreferenceKey: TimePreset.blitzFive.name,
        });
        final board = DiscoveryBoard();
        addTearDown(board.controller.close);
        final strings = await AppLocalizations.delegate.load(locale);
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: GamePage(
              electronicBoardTransport: board,
              maiaEvaluator: (_, _) async => Float32List(4352),
            ),
          ),
        );
        await tester.pumpAndSettle();
        Finder keyed(String key) => find.byKey(ValueKey(key));
        final start = keyed('home-start-game');
        final connect = keyed('chessnut-connect-button');
        final notice = keyed('home-board-status');
        bool canStart() => tester.widget<FilledButton>(start).onPressed != null;
        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          expect(target.hitTestable(), findsOneWidget);
          await tester.tap(target);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        void status(ElectronicBoardConnectionState state) =>
            board.controller.add(
              ElectronicBoardEvent(
                type: 'status',
                connectionState: state,
                boardKind: BoardKind.chessnut,
                boardId: 'chessnut',
                connectionSession: 'session-chessnut',
              ),
            );
        Future<void> position(Map<String, String> pieces) async {
          board.controller.add(
            ElectronicBoardEvent(
              type: 'position',
              connectionSession: 'session-chessnut',
              position: pieces,
            ),
          );
          await tester.pumpAndSettle();
        }

        String noticeText() => tester
            .widget<Text>(
              find.descendant(of: notice, matching: find.byType(Text)),
            )
            .data!;

        expect(canStart(), isTrue);
        expect(notice, findsNothing);
        await openHomeBoardSetup(tester);
        expect(keyed('home-chessnut-toggle'), findsNothing);
        expect(keyed('choose-another-board'), findsNothing);
        expect(
          find.widgetWithText(OutlinedButton, strings.connectBoard),
          findsOneWidget,
        );
        expect(tester.getSize(connect).height, greaterThanOrEqualTo(56));
        await tap(connect);
        expect(board.discoveries, 1);
        expect(find.text(strings.chooseAnotherBoard), findsOneWidget);
        expect(tester.widget<OutlinedButton>(connect).onPressed, isNull);
        // The connection can be cancelled even while discovery is pending.
        await tap(keyed('home-board-play-in-app'));
        expect(canStart(), isTrue);
        expect(board.disconnects, 1);
        expect(keyed('choose-another-board'), findsNothing);
        expect(
          find.widgetWithText(OutlinedButton, strings.connectBoard),
          findsOneWidget,
        );
        await tap(connect);
        board.status(BoardKind.squareOff);
        await tester.pumpAndSettle();
        expect(canStart(), isFalse);
        await closeHomeBoardSetup(tester);
        expect(noticeText(), strings.boardConfirmPosition);
        await tap(notice);
        await tap(keyed('board-confirm-setup'));
        expect(canStart(), isTrue);
        expect(notice, findsNothing);
        expect(
          find.widgetWithText(OutlinedButton, strings.disconnect),
          findsOneWidget,
        );
        await tap(connect);
        expect(canStart(), isTrue);
        expect(
          find.byKey(const ValueKey('time-preset-blitzFive')),
          findsOneWidget,
        );
        await tap(connect);
        status(ElectronicBoardConnectionState.ready);
        await position({});
        expect(canStart(), isFalse);
        await closeHomeBoardSetup(tester);
        expect(noticeText(), strings.boardStartingPosition);
        await position(
          ChessnutProtocol.pieceMapFromFen(chess.Chess.DEFAULT_POSITION),
        );
        expect(canStart(), isTrue);
        expect(notice, findsNothing);
        status(ElectronicBoardConnectionState.disconnected);
        await tester.pumpAndSettle();
        expect(canStart(), isFalse);
        expect(noticeText(), strings.namedBoardDisconnected('Chessnut'));
        expect(keyed('choose-another-board'), findsNothing);
        await tap(notice);
        expect(find.text(strings.chooseAnotherBoard), findsOneWidget);
        expect(
          find.widgetWithText(OutlinedButton, strings.connectBoard),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(OutlinedButton, strings.reconnect),
          findsNothing,
        );
        await tap(connect);
        expect(board.discoveries, 4);
        board.controller.addError(StateError('Test connection stream failure'));
        await tester.pumpAndSettle();
        expect(tester.widget<OutlinedButton>(connect).onPressed, isNotNull);
        expect(find.text(strings.chooseAnotherBoard), findsOneWidget);
        await tap(keyed('home-board-play-in-app'));
        // A late ready event after opting out must not turn board mode back on.
        status(ElectronicBoardConnectionState.ready);
        await tester.pumpAndSettle();
        expect(canStart(), isTrue);
        expect(notice, findsNothing);
        expect(
          find.byKey(const ValueKey('time-preset-blitzFive')),
          findsOneWidget,
        );
        await closeHomeBoardSetup(tester);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      });
    }
  }
}
