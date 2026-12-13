import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:wallrace/main.dart';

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
}
