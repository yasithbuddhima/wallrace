import 'dart:math' as math;

const size = 9;
const center = 40;
const blitzTurnLimit = Duration(seconds: 30);
const directions = [(-1, 0), (1, 0), (0, -1), (0, 1)];

enum ActionKind { move, horizontal, vertical }

typedef GameAction = ({ActionKind kind, int row, int col});

GameAction decodeAction(Object? data) {
  if (data is! List ||
      data.length != 3 ||
      data.any((value) => value is! int) ||
      (data[0] as int) < 0 ||
      (data[0] as int) >= ActionKind.values.length) {
    throw const FormatException('Invalid action');
  }
  return (
    kind: ActionKind.values[data[0] as int],
    row: data[1] as int,
    col: data[2] as int,
  );
}

List<int> encodeAction(GameAction action) => [
      action.kind.index,
      action.row,
      action.col,
    ];

GameAction moveTo(int cell) =>
    (kind: ActionKind.move, row: cell ~/ size, col: cell % size);

int? step(int cell, int dr, int dc) {
  final row = cell ~/ size + dr;
  final col = cell % size + dc;
  return row >= 0 && row < size && col >= 0 && col < size
      ? row * size + col
      : null;
}

class Game {
  Game({this.centerRush = false})
      : positions = centerRush ? [4, 76, 36, 44] : [4, 76],
        stock = List.filled(centerRush ? 4 : 2, centerRush ? 5 : 10);

  final bool centerRush;
  final List<int> positions;
  final List<int> stock;
  final Set<GameAction> walls = {};
  int turn = 0;
  int? winner;

  bool goal(int player, int cell) =>
      centerRush ? cell == center : cell ~/ size == (player == 0 ? 8 : 0);

  bool blocked(int a, int b) {
    if (a ~/ size == b ~/ size) {
      final row = a ~/ size;
      final col = math.min(a % size, b % size);
      return walls.contains((kind: ActionKind.vertical, row: row, col: col)) ||
          walls.contains((kind: ActionKind.vertical, row: row - 1, col: col));
    }
    final row = math.min(a ~/ size, b ~/ size);
    final col = a % size;
    return walls.contains((kind: ActionKind.horizontal, row: row, col: col)) ||
        walls.contains((kind: ActionKind.horizontal, row: row, col: col - 1));
  }

  Set<int> destinations(int player) {
    final result = <int>{};
    final from = positions[player];
    for (final (dr, dc) in directions) {
      final next = step(from, dr, dc);
      if (next == null || blocked(from, next)) continue;
      if (!positions.contains(next)) {
        result.add(next);
        continue;
      }

      final beyond = step(next, dr, dc);
      if (beyond != null &&
          !blocked(next, beyond) &&
          !positions.contains(beyond)) {
        result.add(beyond);
        continue;
      }

      for (final side in [-1, 1]) {
        final diagonal = step(next, dc * side, dr * side);
        if (diagonal != null &&
            !blocked(next, diagonal) &&
            !positions.contains(diagonal)) {
          result.add(diagonal);
        }
      }
    }
    return result;
  }

  // Walls must preserve routes on the board with pawns treated as movable.
  int? distance(int player) {
    final distances = List.filled(size * size, -1);
    final start = positions[player];
    distances[start] = 0;
    final queue = [start];
    for (var i = 0; i < queue.length; i++) {
      final cell = queue[i];
      if (goal(player, cell)) return distances[cell];
      for (final (dr, dc) in directions) {
        final next = step(cell, dr, dc);
        if (next != null && distances[next] == -1 && !blocked(cell, next)) {
          distances[next] = distances[cell] + 1;
          queue.add(next);
        }
      }
    }
    return null;
  }

  String? errorFor(GameAction action) {
    if (winner != null) return 'The match is over.';
    final (:kind, :row, :col) = action;
    final bound = kind == ActionKind.move ? size : size - 1;
    if (row < 0 || row >= bound || col < 0 || col >= bound) {
      return 'That action is outside the board.';
    }
    if (kind == ActionKind.move) {
      return destinations(turn).contains(row * size + col)
          ? null
          : 'Choose a highlighted destination.';
    }
    if (stock[turn] == 0) return 'You are out of walls.';
    for (final wall in walls) {
      final dr = (row - wall.row).abs();
      final dc = (col - wall.col).abs();
      if ((dr == 0 && dc == 0) ||
          (wall.kind == kind &&
              (kind == ActionKind.horizontal
                  ? dr == 0 && dc == 1
                  : dc == 0 && dr == 1))) {
        return 'Walls cannot cross or overlap.';
      }
    }
    walls.add(action);
    final open = List.generate(
      positions.length,
      distance,
    ).every((d) => d != null);
    walls.remove(action);
    return open ? null : 'Every player needs an open route to the goal.';
  }

  Iterable<GameAction> legalActions() sync* {
    if (winner != null) return;
    yield* destinations(turn).map(moveTo);
    if (stock[turn] == 0) return;
    for (final kind in [ActionKind.horizontal, ActionKind.vertical]) {
      for (var row = 0; row < size - 1; row++) {
        for (var col = 0; col < size - 1; col++) {
          final action = (kind: kind, row: row, col: col);
          if (errorFor(action) == null) yield action;
        }
      }
    }
  }

  String? play(GameAction action) {
    final error = errorFor(action);
    if (error != null) return error;
    applyLegal(action);
    return null;
  }

  // The engine calls this only with actions yielded by legalActions.
  void applyLegal(GameAction action, {bool advance = true}) {
    if (action.kind == ActionKind.move) {
      positions[turn] = action.row * size + action.col;
      if (goal(turn, positions[turn])) {
        winner = turn;
        return;
      }
    } else {
      walls.add(action);
      stock[turn]--;
    }
    if (!advance) return;
    for (var i = 0; i < positions.length; i++) {
      turn = (turn + 1) % positions.length;
      if (!centerRush || legalActions().isNotEmpty) break;
    }
  }

  bool forfeitTurn(int player) {
    if (centerRush || winner != null || turn != player) return false;
    winner = 1 - player;
    return true;
  }

  Game copy() {
    return Game(centerRush: centerRush)
      ..positions.setAll(0, positions)
      ..stock.setAll(0, stock)
      ..walls.addAll(walls)
      ..turn = turn
      ..winner = winner;
  }
}

String actionLabel(GameAction action) {
  final cell =
      String.fromCharCode(65 + action.col) + (action.row + 1).toString();
  return switch (action.kind) {
    ActionKind.move => 'Move to ' + cell,
    ActionKind.horizontal => 'Horizontal wall at ' + cell,
    ActionKind.vertical => 'Vertical wall at ' + cell,
  };
}
