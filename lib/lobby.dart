import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'game.dart';
import 'lan_invite.dart';

void send(WebSocket socket, List<Object> message) {
  if (socket.readyState == WebSocket.open) socket.add(jsonEncode(message));
}

class Matchmaking {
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
      final room = Room(code, () => _privateRooms.remove(code));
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
  Room(this.code, this.onWaitingDisconnect);

  final String code;
  final void Function() onWaitingDisconnect;
  final Game game = Game();
  final List<WebSocket> peers = [];
  bool ended = false;

  void add(WebSocket socket) {
    final seat = peers.length;
    peers.add(socket);
    socket.listen(
      (Object? data) => receive(socket, seat, data),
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
    }
  }

  void receive(WebSocket socket, int seat, Object? data) {
    if (ended || peers.length != 2 || game.turn != seat) {
      send(socket, ['error', 'Wait for your turn.']);
      return;
    }
    if (data is! String || data.length > 128) {
      send(socket, ['error', 'Invalid action.']);
      return;
    }
    try {
      final action = decodeAction(jsonDecode(data));
      final error = game.play(action);
      if (error != null) {
        send(socket, ['error', error]);
        return;
      }
      for (final peer in peers) {
        send(peer, ['action', encodeAction(action)]);
      }
    } on FormatException {
      send(socket, ['error', 'Invalid action.']);
    }
  }

  void disconnect() {
    if (ended) return;
    ended = true;
    if (peers.length == 1) onWaitingDisconnect();
    for (final peer in peers) {
      if (peers.length == 2 && game.winner == null) {
        send(peer, ['left', 'Your opponent disconnected.']);
      }
      peer.close();
    }
  }
}
