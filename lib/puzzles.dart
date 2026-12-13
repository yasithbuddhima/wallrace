import 'game.dart';

const puzzleBot = 7;

class Puzzle {
  const Puzzle({
    required this.title,
    required this.hint,
    required this.moves,
    required this.positions,
    this.stock = const [0, 0],
    this.walls = const [],
  });

  final String title;
  final String hint;
  final int moves;
  final List<int> positions;
  final List<int> stock;
  final List<GameAction> walls;

  Game newGame() => Game()
    ..positions.setAll(0, positions)
    ..stock.setAll(0, stock)
    ..walls.addAll(walls);
}

const puzzles = [
  Puzzle(
    title: 'Straight jump',
    hint: 'The square past Blue is clear.',
    moves: 1,
    positions: [58, 67],
  ),
  Puzzle(
    title: 'At the edge',
    hint:
        'The board edge blocks the jump. Look for an open diagonal around Blue.',
    moves: 1,
    positions: [67, 76],
    walls: [(kind: ActionKind.vertical, row: 7, col: 4)],
  ),
  Puzzle(
    title: 'Two steps home',
    hint: 'The shortest route runs straight toward the bottom edge.',
    moves: 2,
    positions: [55, 33],
  ),
  Puzzle(
    title: 'Hold the line',
    hint:
        'Block Blue’s direct route first, then go around the wall below Jade.',
    moves: 3,
    positions: [67, 13],
    stock: [1, 0],
    walls: [
      (kind: ActionKind.vertical, row: 1, col: 3),
      (kind: ActionKind.vertical, row: 1, col: 4),
      (kind: ActionKind.horizontal, row: 7, col: 4),
    ],
  ),
];
