import 'package:flutter_test/flutter_test.dart';
import 'package:wallrace/engine.dart';
import 'package:wallrace/game.dart';

GameAction wall(ActionKind kind, int row, int col) =>
    (kind: kind, row: row, col: col);

void main() {
  test('duel setup, movement and goal row', () {
    final game = Game();
    expect(game.positions, [4, 76]);
    expect(game.stock, [10, 10]);
    expect(game.play(moveTo(13)), isNull);
    expect(game.turn, 1);
    expect(game.play(moveTo(58)), isNotNull);
    game.positions[1] = 16;
    expect(game.play(moveTo(7)), isNull);
    expect(game.winner, 1);
    expect(game.legalActions(), isEmpty);
  });

  test('clear straight jump takes priority over diagonal moves', () {
    final game = Game()..positions.setAll(0, [40, 49]);
    expect(game.destinations(0), contains(58));
    expect(game.destinations(0), isNot(contains(48)));
    game.walls.add(wall(ActionKind.horizontal, 5, 4));
    expect(game.destinations(0), containsAll([48, 50]));
    expect(game.destinations(0), isNot(contains(58)));
    game.walls.add(wall(ActionKind.vertical, 5, 4));
    expect(game.destinations(0), isNot(contains(50)));
  });

  test('jump can turn at the edge of the board', () {
    final game = Game()..positions.setAll(0, [67, 76]);
    expect(game.destinations(0), containsAll([75, 77]));
  });

  test('a legal wall blocks two edges and spends exactly one wall', () {
    final game = Game();
    expect(game.play(wall(ActionKind.horizontal, 2, 3)), isNull);
    expect(game.stock, [9, 10]);
    expect(game.turn, 1);
    expect(game.blocked(21, 30), isTrue);
    expect(game.blocked(22, 31), isTrue);
    expect(game.blocked(23, 32), isFalse);
    expect(game.play(wall(ActionKind.vertical, 2, 3)), isNotNull);
    expect(game.play(wall(ActionKind.horizontal, 2, 4)), isNotNull);
    expect(game.play(wall(ActionKind.horizontal, 2, 5)), isNull);
  });

  test('rejected Golden Path wall does not change the board or turn', () {
    final game = Game()..positions[0] = 0;
    expect(game.play(wall(ActionKind.vertical, 0, 0)), isNull);
    final closingWall = wall(ActionKind.horizontal, 1, 0);
    expect(game.play(closingWall), contains('open route'));
    expect(game.walls, isNot(contains(closingWall)));
    expect(game.turn, 1);
    expect(game.stock[1], 10);
    expect(game.distance(0), isNotNull);
  });

  test('Center Rush rotates through four players and awards the center', () {
    final game = Game(centerRush: true);
    expect(game.positions, [4, 76, 36, 44]);
    expect(game.stock, [5, 5, 5, 5]);
    for (final destination in [13, 67, 37, 43]) {
      expect(game.play(moveTo(destination)), isNull);
    }
    expect(game.turn, 0);
    game.positions[0] = 31;
    expect(game.play(moveTo(center)), isNull);
    expect(game.winner, 0);
  });

  test('all 32 bots return a legal winning action when available', () {
    final game = Game()..positions[0] = 66;
    expect(List.generate(botCount, botName).toSet(), hasLength(32));
    for (var id = 0; id < botCount; id++) {
      expect(chooseAction(game, id), moveTo(75), reason: botName(id));
    }
  });

  test('analysis scores a played move and a legal recommendation', () {
    final game = Game();
    final played = moveTo(13);
    final grade = analyzeMatch(false, [played]).single;
    expect(grade.player, 0);
    expect(grade.played, played);
    expect(grade.accuracy, inInclusiveRange(0, 100));
    expect(game.errorFor(grade.suggested), isNull);
  });
}
