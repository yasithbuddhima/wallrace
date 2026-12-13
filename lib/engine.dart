import 'dart:math' as math;

import 'game.dart';

const styles = [
  (name: 'Sprinter', progress: 1.65, delay: .9, reserve: 1.3),
  (name: 'Sentinel', progress: 1.25, delay: 1.65, reserve: .85),
  (name: 'Surveyor', progress: 1.4, delay: 1.25, reserve: 1.1),
  (name: 'Architect', progress: 1.35, delay: 1.8, reserve: .55),
  (name: 'Steward', progress: 1.55, delay: 1.45, reserve: 1.75),
  (name: 'Pursuer', progress: 1.85, delay: 1.45, reserve: .7),
  (name: 'Blockade', progress: 1.1, delay: 2.1, reserve: .7),
  (name: 'Pathfinder', progress: 1.65, delay: 1.65, reserve: 1.15),
];
const levels = ['Scout', 'Tactician', 'Expert', 'Master'];
const botCount = 32;
const _lookahead = [0, 2, 4, 6];
const _terminal = 10000.0;

String botName(int id) =>
    styles[id % styles.length].name + ' · ' + levels[id ~/ styles.length];

double _value(Game game, int player, int style) {
  if (game.winner case final winner?)
    return winner == player ? _terminal : -_terminal;
  final profile = styles[style];
  final own = game.distance(player)!;
  final closest = [
    for (var i = 0; i < game.positions.length; i++)
      if (i != player) game.distance(i)!,
  ].reduce(math.min);
  return closest * profile.delay -
      own * profile.progress +
      game.stock[player] * profile.reserve;
}

typedef _Rated = ({GameAction action, double score});

List<_Rated> _rank(Game game, int style) {
  final player = game.turn;
  final ranked = [
    for (final action in game.legalActions())
      (
        action: action,
        score: _value(
          game.copy()..applyLegal(action, advance: false),
          player,
          style,
        ),
      ),
  ];
  ranked.sort((a, b) {
    final score = b.score.compareTo(a.score);
    if (score != 0) return score;
    final kind = a.action.kind.index.compareTo(b.action.kind.index);
    if (kind != 0) return kind;
    final row = a.action.row.compareTo(b.action.row);
    return row != 0 ? row : a.action.col.compareTo(b.action.col);
  });
  return ranked;
}

GameAction chooseAction(Game game, int id) {
  final style = id % styles.length;
  final ranked = _rank(game, style);
  final candidateCount = _lookahead[id ~/ styles.length];
  if (candidateCount == 0 || ranked.first.score == _terminal)
    return ranked.first.action;

  var best = ranked.first.action;
  var bestValue = double.negativeInfinity;
  for (final candidate in ranked.take(candidateCount)) {
    final replyPosition = game.copy()..applyLegal(candidate.action);
    final reply = _rank(replyPosition, 7).first.action;
    replyPosition.applyLegal(reply, advance: false);
    final score = _value(replyPosition, game.turn, style);
    if (score > bestValue) {
      best = candidate.action;
      bestValue = score;
    }
  }
  return best;
}

typedef MoveGrade = ({
  int player,
  GameAction played,
  GameAction suggested,
  double accuracy,
});

List<MoveGrade> analyzeMatch(bool centerRush, List<GameAction> history) {
  final replay = Game(centerRush: centerRush);
  final grades = <MoveGrade>[];
  for (final action in history) {
    final player = replay.turn;
    final ranked = _rank(replay, 7);
    final played = ranked.firstWhere((entry) => entry.action == action);
    final loss = ranked.first.score - played.score;
    grades.add((
      player: player,
      played: action,
      suggested: ranked.first.action,
      accuracy: (100 - 10 * loss).clamp(0, 100).toDouble(),
    ));
    replay.applyLegal(action);
  }
  return grades;
}
