import 'dart:convert';
import 'dart:math';

import 'game.dart';
import 'replay_storage_native.dart'
    if (dart.library.js_interop) 'replay_storage_web.dart' as local;

class MatchReplay {
  MatchReplay({
    required this.label,
    required this.centerRush,
    required Iterable<GameAction> actions,
    this.timedOutPlayer,
  })  : savedAt = DateTime.now(),
        _nonce = Random.secure().nextInt(1 << 30),
        actions = List.unmodifiable(actions);

  MatchReplay._(this.label, this.centerRush, this.actions, this.timedOutPlayer,
      this.savedAt, this._nonce);

  final String label;
  final bool centerRush;
  final List<GameAction> actions;
  final int? timedOutPlayer;
  final DateTime savedAt;
  final int _nonce;

  String get id =>
      savedAt.microsecondsSinceEpoch.toString() + '-' + _nonce.toString();

  String encode() => jsonEncode({
        'label': label,
        'centerRush': centerRush,
        'actions': actions.map(encodeAction).toList(),
        'timeout': timedOutPlayer,
        'savedAt': savedAt.microsecondsSinceEpoch,
        'nonce': _nonce,
      });

  static MatchReplay? decode(String source) {
    try {
      final data = jsonDecode(source) as Map<String, dynamic>;
      final replay = MatchReplay._(
        data['label'] as String,
        data['centerRush'] as bool,
        List.unmodifiable((data['actions'] as List).map(decodeAction)),
        data['timeout'] as int?,
        DateTime.fromMicrosecondsSinceEpoch(data['savedAt'] as int),
        data['nonce'] as int,
      );
      replay.frames();
      return replay;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  List<Game> frames() {
    final game = Game(centerRush: centerRush);
    final frames = [game.copy()];
    for (final action in actions) {
      if (game.play(action) != null)
        throw const FormatException('Invalid replay move.');
      frames.add(game.copy());
    }
    if (timedOutPlayer case final player?) {
      if (!game.forfeitTurn(player))
        throw const FormatException('Invalid replay timeout.');
      frames.add(game.copy());
    }
    if (game.winner == null)
      throw const FormatException('Replay is incomplete.');
    return frames;
  }
}

class ReplayStore {
  Future<List<MatchReplay>> load() async {
    final entries = await local.readReplays();
    return entries.map(MatchReplay.decode).whereType<MatchReplay>().toList()
      ..sort((first, second) => second.savedAt.compareTo(first.savedAt));
  }

  Future<void> save(MatchReplay replay) =>
      local.writeReplay(replay.id, replay.encode());

  Future<void> remove(MatchReplay replay) => local.deleteReplay(replay.id);
}
