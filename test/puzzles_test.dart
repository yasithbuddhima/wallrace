import 'package:flutter_test/flutter_test.dart';
import 'package:wallrace/engine.dart';
import 'package:wallrace/game.dart';
import 'package:wallrace/puzzles.dart';

void main() {
  test('every puzzle has a legal solution within its move budget', () {
    final lines = [
      [moveTo(76)],
      [moveTo(75)],
      [moveTo(64), moveTo(73)],
      [(kind: ActionKind.horizontal, row: 0, col: 3), moveTo(66), moveTo(75)],
    ];
    for (final (index, puzzle) in puzzles.indexed) {
      final game = puzzle.newGame();
      expect(game.distance(0), isNotNull, reason: puzzle.title);
      expect(game.distance(1), isNotNull, reason: puzzle.title);
      expect(lines[index], hasLength(puzzle.moves));
      for (final action in lines[index]) {
        expect(game.play(action), isNull, reason: puzzle.title);
        if (game.winner == null) {
          expect(game.play(chooseAction(game, puzzleBot)), isNull);
          expect(game.winner, isNull, reason: puzzle.title);
        }
      }
      expect(game.winner, 0, reason: puzzle.title);
      expect(puzzle.newGame().positions, puzzle.positions);
    }
  });
}
