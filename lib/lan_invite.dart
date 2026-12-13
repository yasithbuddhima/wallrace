const roomAlphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

class LanInvite {
  const LanInvite(this.host, this.port, this.room);

  final String host;
  final int port;
  final String room;

  static final _format = RegExp(
    r'^(\d{1,3}(?:\.\d{1,3}){3}):(\d{1,5})/([' + roomAlphabet + ']{6})\$',
    caseSensitive: false,
  );

  static LanInvite? tryParse(String text) {
    final match = _format.firstMatch(text.trim());
    if (match == null) return null;
    final octets = match[1]!.split('.').map(int.parse).toList();
    final port = int.parse(match[2]!);
    if (octets.any((part) => part > 255) ||
        octets.first == 0 ||
        octets.first == 127 ||
        octets.first >= 224 ||
        port == 0 ||
        port > 65535) {
      return null;
    }
    return LanInvite(octets.join('.'), port, match[3]!.toUpperCase());
  }

  Uri get endpoint => Uri(
        scheme: 'ws',
        host: host,
        port: port,
        path: '/ws',
        queryParameters: {'mode': 'join', 'code': room},
      );

  @override
  String toString() => '$host:$port/$room';
}
