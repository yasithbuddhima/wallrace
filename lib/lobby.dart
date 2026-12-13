import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'game.dart';
import 'lan_invite.dart';

void send(WebSocket socket, List<Object> message) {
  if (socket.readyState != WebSocket.open) return;
  try {
    socket.add(jsonEncode(message));
  } on StateError {
    // The sink can close before the WebSocket updates its readyState.
  }
}

class Matchmaking {
  Matchmaking({this.blitzLimit = blitzTurnLimit});

  final Duration blitzLimit;
  final _random = Random.secure();
  final _privateRooms = <String, Room>{};
  Room? _publicRoom;

  String _roomCode() {
    const alphabet = roomAlphabet;
    String code;
    do {
      code = List.generate(
        6,
        (_) => alphabet[_random.nextInt(alphabet.length)],
      ).join();
    } while (_privateRooms.containsKey(code));
    return code;
  }

  void connect(WebSocket socket, Map<String, String> query) {
    final mode = query['mode'];
    if (mode == 'create') {
      final code = _roomCode();
      final room = Room(
        code,
        () => _privateRooms.remove(code),
        turnLimit: query['blitz'] == '1' ? blitzLimit : null,
      );
      _privateRooms[code] = room;
      room.add(socket);
      return;
    }
    if (mode == 'join') {
      final room = _privateRooms.remove(query['code']?.trim().toUpperCase());
      if (room == null) {
        send(socket, ['error', 'That room is unavailable.']);
        socket.close();
      } else {
        room.add(socket);
      }
      return;
    }
    if (mode != 'public') {
      send(socket, ['error', 'Choose an online mode.']);
      socket.close();
      return;
    }
    final waiting = _publicRoom;
    if (waiting != null) {
      _publicRoom = null;
      waiting.add(socket);
    } else {
      late final Room room;
      room = Room('', () {
        if (identical(_publicRoom, room)) _publicRoom = null;
      });
      _publicRoom = room;
      room.add(socket);
    }
  }
}

class Room {
  Room(this.code, this.onWaitingDisconnect, {this.turnLimit});

  final String code;
  final void Function() onWaitingDisconnect;
  final Duration? turnLimit;
  Timer? _turnTimer;
  Game game = Game();
  final _rematchVotes = <int>{};
  final List<WebSocket> peers = [];
  bool ended = false;

  void add(WebSocket socket) {
    peers.add(socket);
    socket.listen(
      (Object? data) => receive(socket, data),
      onDone: disconnect,
      onError: (Object _) => disconnect(),
      cancelOnError: true,
    );
    if (peers.length == 1) {
      send(socket, ['waiting', code]);
    } else {
      for (var player = 0; player < peers.length; player++) {
        send(peers[player], ['ready', player, code]);
      }
      beginTurn();
    }
  }

  void receive(WebSocket socket, Object? data) {
    if (ended || peers.length != 2) {
      send(socket, ['error', 'Wait for your turn.']);
      return;
    }
    if (data is! String || data.length > 128) {
      send(socket, ['error', 'Invalid action.']);
      return;
    }
    try {
      final packet = jsonDecode(data);
      final seat = peers.indexOf(socket);
      if (packet case ['rematch']) {
        requestRematch(socket, seat);
        return;
      }
      if (game.turn != seat) {
        send(socket, ['error', 'Wait for your turn.']);
        return;
      }
      final action = decodeAction(packet);
      final error = game.play(action);
      if (error != null) {
        send(socket, ['error', error]);
        return;
      }
      for (final peer in peers) {
        send(peer, ['action', encodeAction(action)]);
      }
      beginTurn();
    } on FormatException {
      send(socket, ['error', 'Invalid action.']);
    }
  }

  void requestRematch(WebSocket socket, int seat) {
    if (game.winner == null) {
      send(socket, ['error', 'Finish this match before requesting a rematch.']);
      return;
    }
    if (!_rematchVotes.add(seat)) return;
    if (_rematchVotes.length == peers.length) {
      _rematchVotes.clear();
      peers.setAll(0, peers.reversed.toList());
      game = Game();
      for (final (player, peer) in peers.indexed) {
        send(peer, ['rematch', player]);
      }
      beginTurn();
    } else {
      for (final peer in peers) {
        send(peer, ['rematch-vote', seat]);
      }
    }
  }

  void beginTurn() {
    _turnTimer?.cancel();
    final limit = turnLimit;
    if (limit == null || ended || game.winner != null) return;
    for (final peer in peers) {
      send(peer, ['clock', limit.inMilliseconds]);
    }
    final player = game.turn;
    _turnTimer = Timer(limit, () {
      if (ended || !game.forfeitTurn(player)) return;
      for (final peer in peers) {
        send(peer, ['timeout', player]);
      }
    });
  }

  void disconnect() {
    if (ended) return;
    ended = true;
    _turnTimer?.cancel();
    if (peers.length == 1) onWaitingDisconnect();
    for (final peer in peers) {
      if (peers.length == 2 && game.winner == null) {
        send(peer, ['left', 'Your opponent disconnected.']);
      }
      peer.close().ignore();
    }
  }
}
