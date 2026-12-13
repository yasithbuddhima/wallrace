import 'dart:io';

import '../lib/lobby.dart';

export '../lib/lobby.dart' show Matchmaking;

void main(List<String> args) async {
  final port = args.isEmpty ? 8080 : int.parse(args.first);
  final host = args.length < 2 ? '127.0.0.1' : args[1];
  final server = await HttpServer.bind(host, port);
  final matchmaking = Matchmaking();
  stdout.writeln('Wallrace lobby listening on ws://$host:$port/ws');
  await for (final request in server) {
    if (request.uri.path != '/ws' ||
        !WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      continue;
    }
    try {
      final socket = await WebSocketTransformer.upgrade(request);
      socket.pingInterval = const Duration(seconds: 25);
      matchmaking.connect(socket, request.uri.queryParameters);
    } on WebSocketException catch (error) {
      stderr.writeln(error);
    }
  }
}
