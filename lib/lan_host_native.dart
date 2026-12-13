import 'dart:async';
import 'dart:io';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'lobby.dart';

const supportsLanHosting = true;

WebSocketChannel connectLanSocket(Uri address) {
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  final socket = IOWebSocketChannel.connect(
    address,
    customClient: client,
    connectTimeout: const Duration(seconds: 8),
  );
  unawaited(socket.ready.then<void>(
    (_) => client.close(),
    onError: (Object _) => client.close(force: true),
  ));
  return socket;
}

Future<LanHost> openLanHost() async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
    includeLinkLocal: true,
  );
  interfaces.sort((a, b) => _priority(a.name).compareTo(_priority(b.name)));
  final addresses = {
    for (final interface in interfaces)
      if (!_mobileDataOrVpn.hasMatch(interface.name))
        for (final address in interface.addresses)
          if (!address.isLoopback && address.address != '0.0.0.0')
            address.address,
  }.toList(growable: false);
  if (addresses.isEmpty) {
    throw const SocketException('No local IPv4 network is available.');
  }

  return LanHost.bind(addresses);
}

final _mobileDataOrVpn = RegExp(
  r'^(?:v4-)?(?:rmnet|ccmni|pdp|wwan|tun|tap|dummy|ipsec)',
  caseSensitive: false,
);

int _priority(String name) {
  if (RegExp(r'^(wlan|swlan|wifi|ap|softap)').hasMatch(name)) return 0;
  if (name.startsWith('eth') || name.startsWith('en')) return 1;
  return 2;
}

class LanHost {
  LanHost._(this._server, this.addresses);

  static Future<LanHost> bind(List<String> addresses) async {
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    final host = LanHost._(server, List.unmodifiable(addresses));
    server.listen(host._handle);
    return host;
  }

  final HttpServer _server;
  final List<String> addresses;
  final _lobby = Matchmaking();
  final _peers = <WebSocket>{};
  bool _hostCreated = false;
  bool _closed = false;

  int get port => _server.port;

  Future<void> _handle(HttpRequest request) async {
    final mode = request.uri.queryParameters['mode'];
    final hosting = mode == 'create' &&
        !_hostCreated &&
        request.connectionInfo?.remoteAddress.isLoopback == true;
    if (_closed ||
        request.uri.path != '/ws' ||
        (!hosting && mode != 'join') ||
        !WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    if (hosting) _hostCreated = true;
    final WebSocket socket;
    try {
      socket = await WebSocketTransformer.upgrade(request);
    } on WebSocketException {
      if (hosting) _hostCreated = false;
      return;
    }
    if (_closed) {
      await socket.close();
      return;
    }

    socket.pingInterval = const Duration(seconds: 8);
    _peers.add(socket);
    unawaited(socket.done.then<void>(
      (_) {
        _peers.remove(socket);
      },
      onError: (Object _) {
        _peers.remove(socket);
      },
    ));
    _lobby.connect(socket, request.uri.queryParameters);
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final peers = _peers.toList();
    _peers.clear();
    final serverClosed = _server.close(force: true);
    await Future.wait([
      serverClosed,
      for (final peer in peers) peer.close(),
    ]);
  }
}
