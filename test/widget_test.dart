import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Size;

import 'package:flutter/material.dart' show MaterialApp;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:wallrace/board.dart';
import 'package:wallrace/main.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

void main() {
  testWidgets('local duel accepts a move and a wall', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(const Wallrace());
      expect(find.text('Jade to play'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('E2'));
      await tester.pumpAndSettle();
      expect(find.text('Blue to play'), findsOneWidget);

      final chooseWall = find.text('Wall H');
      await tester.ensureVisible(chooseWall);
      await tester.tap(chooseWall);
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Wall at row 3, column 3'));
      await tester.pumpAndSettle();
      final place = find.text('Place wall');
      await tester.ensureVisible(place);
      await tester.tap(place);
      await tester.pumpAndSettle();

      expect(find.text('Jade to play'), findsOneWidget);
      expect(find.text('9 walls'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('wall controls fit on a narrow Android viewport', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const Wallrace());
    expect(tester.takeException(), isNull);

    final wall = find.text('Wall V');
    await tester.ensureVisible(wall);
    await tester.tap(wall);
    await tester.pumpAndSettle();
    expect(find.text('Select a groove intersection, then place your wall.'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed invite leaves the bot fallback available',
      (tester) async {
    await tester.pumpWidget(const Wallrace());
    await tester.tap(find.text('Multiplayer'));
    await tester.pumpAndSettle();

    final join = find.text('Join');
    await tester.ensureVisible(join);
    await tester.tap(join);
    await tester.pumpAndSettle();
    expect(
        find.text('Enter the full invite code from the host.'), findsOneWidget);

    final bot = find.text('Play a bot');
    await tester.ensureVisible(bot);
    await tester.tap(bot);
    await tester.pumpAndSettle();
    expect(find.text('Jade to play'), findsOneWidget);
    expect(find.text('Blue · Bot'), findsOneWidget);
    expect(find.text('AI opponent'), findsOneWidget);
  });

  testWidgets('the first puzzle can be won and advanced', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(const Wallrace());
      await tester.tap(find.text('Puzzles'));
      await tester.pumpAndSettle();
      final winningJump = find.bySemanticsLabel('E9');
      await tester.ensureVisible(winningJump);
      await tester.tap(winningJump);
      await tester.pumpAndSettle();
      expect(find.text('Puzzle solved'), findsOneWidget);
      final next = find.text('Next puzzle');
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('Get Jade to the goal in 1 move.'), findsOneWidget);
      expect(find.text('At the edge'), findsWidgets);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('a LAN guest can finish the current board against a bot',
      (tester) async {
    final channel = TestLanChannel();
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
          MaterialApp(home: MatchPage(connectToPeer: (_) => channel)));
      await tester.tap(find.text('Multiplayer'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.bySemanticsLabel('Invite code'), '192.168.1.5:5000/ABCD23');
      await tester.tap(find.text('Join'));
      channel.packet(['ready', 1, 'ABCD23']);
      channel.packet([
        'action',
        [0, 1, 4]
      ]);
      channel.packet([
        'action',
        [0, 7, 4]
      ]);
      channel.packet([
        'action',
        [1, 2, 3]
      ]);
      channel.packet(['left', 'Your opponent disconnected.']);
      await tester.pumpAndSettle();
      final takeover = find.text('Finish against bot');
      await tester.ensureVisible(takeover);
      await tester.tap(takeover);
      await tester.pumpAndSettle();
      expect(find.text('Blue to play'), findsOneWidget);
      expect(find.text('Jade · Bot'), findsOneWidget);
      expect(find.text('Blue · You'), findsOneWidget);
      expect(find.text('9 walls'), findsOneWidget);
      expect(find.bySemanticsLabel('Jade on E2'), findsOneWidget);
      expect(find.bySemanticsLabel('Blue on E8'), findsOneWidget);
    } finally {
      semantics.dispose();
      await channel.packets.close();
    }
  });

  testWidgets('a local Blitz duel ends when the active clock expires',
      (tester) async {
    await tester.pumpWidget(const Wallrace());
    final toggle = find.text('Blitz duel');
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pump();
    expect(find.text('Jade · 0:30'), findsOneWidget);
    await tester.pump(const Duration(seconds: 31));
    expect(find.text('Blue wins'), findsOneWidget);
    expect(find.text('Jade ran out of time.'), findsOneWidget);
  });

  testWidgets('keyboard selection can move an orb and place a wall',
      (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(const Wallrace());
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(tester.widget<Board>(find.byType(Board)).keyboardCursor, 13);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Jade on E2'), findsOneWidget);
      expect(find.text('Blue to play'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.text('Place wall'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Jade to play'), findsOneWidget);
      expect(find.text('9 walls'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });
}

class TestLanChannel extends Fake implements WebSocketChannel {
  final packets = StreamController<Object?>();
  final output = TestLanSink();

  void packet(List<Object> content) => packets.add(jsonEncode(content));

  @override
  Stream<Object?> get stream => packets.stream;

  @override
  Future<void> get ready async {}

  @override
  WebSocketSink get sink => output;
}

class TestLanSink extends Fake implements WebSocketSink {
  @override
  Future<void> close([int? closeCode, String? closeReason]) async {}
}
