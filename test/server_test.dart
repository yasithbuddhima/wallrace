import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../bin/server.dart';

class Peer {
  Peer(this.socket)
      : inbox = StreamIterator(
          socket.map((message) => jsonDecode(message as String)),
        );

  final WebSocket socket;
  final StreamIterator<dynamic> inbox;

  Future<List<dynamic>> next() async {
    expect(await inbox.moveNext().timeout(const Duration(seconds: 4)), isTrue);
    return inbox.current as List<dynamic>;
  }

  void move(List<Object> action) => socket.add(jsonEncode(action));
}

void main() {
  late HttpServer server;
  late List<Peer> peers;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    peers = [];
    final lobby = Matchmaking(blitzLimit: const Duration(milliseconds: 900));
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      lobby.connect(socket, request.uri.queryParameters);
    });
  });

  tearDown(() async {
    for (final peer in peers) {
      await peer.socket.close();
      await peer.inbox.cancel();
    }
    await server.close(force: true);
  });

  Future<Peer> connect(String mode,
      [String code = '', bool blitz = false]) async {
    final url = Uri(
      scheme: 'ws',
      host: '127.0.0.1',
      port: server.port,
      path: '/ws',
      queryParameters: {'mode': mode, 'code': code, if (blitz) 'blitz': '1'},
    );
    final peer = Peer(await WebSocket.connect(url.toString()));
    peers.add(peer);
    return peer;
  }

  test('public queue pairs peers and rejects an out-of-turn action', () async {
    final first = await connect('public');
    expect(await first.next(), ['waiting', '']);
    final second = await connect('public');
    expect(await first.next(), ['ready', 0, '']);
    expect(await second.next(), ['ready', 1, '']);

    second.move([0, 7, 4]);
    expect(await second.next(), ['error', 'Wait for your turn.']);
    first.move([0, 1, 4]);
    expect(await first.next(), [
      'action',
      [0, 1, 4],
    ]);
    expect(await second.next(), [
      'action',
      [0, 1, 4],
    ]);
    second.move([0, 7, 4]);
    expect(await second.next(), [
      'action',
      [0, 7, 4],
    ]);
    expect(await first.next(), [
      'action',
      [0, 7, 4],
    ]);
  });

  test('a private room uses its code and propagates disconnection', () async {
    final host = await connect('create');
    final waiting = await host.next();
    final code = waiting[1] as String;
    expect(code, hasLength(6));

    final guest = await connect('join', code.toLowerCase());
    expect(await host.next(), ['ready', 0, code]);
    expect(await guest.next(), ['ready', 1, code]);
    final extra = await connect('join', code);
    expect(await extra.next(), ['error', 'That room is unavailable.']);

    await guest.socket.close();
    expect(await host.next(), ['left', 'Your opponent disconnected.']);
  });

  test('finished players can agree to replay with swapped seats', () async {
    final first = await connect('public');
    await first.next();
    final second = await connect('public');
    await first.next();
    await second.next();

    first.move(['rematch']);
    expect((await first.next()).first, 'error');
    for (var row = 1; row <= 8; row++) {
      first.move([0, row, 4]);
      expect((await first.next()).first, 'action');
      expect((await second.next()).first, 'action');
      if (row < 8) {
        second.move([0, 8, row.isOdd ? 3 : 2]);
        expect((await first.next()).first, 'action');
        expect((await second.next()).first, 'action');
      }
    }
    first.move(['rematch']);
    expect(await first.next(), ['rematch-vote', 0]);
    expect(await second.next(), ['rematch-vote', 0]);
    second.move(['rematch']);
    expect(await first.next(), ['rematch', 1]);
    expect(await second.next(), ['rematch', 0]);
    second.move([0, 1, 4]);
    expect(await first.next(), [
      'action',
      [0, 1, 4]
    ]);
    expect(await second.next(), [
      'action',
      [0, 1, 4]
    ]);
  });

  test('Blitz refreshes the clock on a legal move and broadcasts timeout',
      () async {
    final first = await connect('create', '', true);
    final code = (await first.next())[1] as String;
    final second = await connect('join', code);
    expect((await first.next()).first, 'ready');
    expect((await second.next()).first, 'ready');
    expect(await first.next(), ['clock', 900]);
    expect(await second.next(), ['clock', 900]);

    first.move([0, 1, 4]);
    expect((await first.next()).first, 'action');
    expect((await second.next()).first, 'action');
    expect(await first.next(), ['clock', 900]);
    expect(await second.next(), ['clock', 900]);
    expect(await first.next(), ['timeout', 1]);
    expect(await second.next(), ['timeout', 1]);
  });
}
