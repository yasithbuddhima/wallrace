import 'package:web_socket_channel/web_socket_channel.dart';

const supportsLanHosting = false;

class LanHost {
  List<String> get addresses => const [];
  int get port => throw UnsupportedError('Hosting requires the native app.');

  Future<void> close() async {}
}

Future<LanHost> openLanHost() async =>
    throw UnsupportedError('Hosting requires the native app.');

WebSocketChannel connectLanSocket(Uri address) =>
    WebSocketChannel.connect(address);
