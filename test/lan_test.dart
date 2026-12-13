import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wallrace/lan_host_native.dart';
import 'package:wallrace/lan_invite.dart';

Future<List<dynamic>> nextPacket(StreamIterator<dynamic> messages) async {
  expect(await messages.moveNext().timeout(const Duration(seconds: 4)), isTrue);
  return jsonDecode(messages.current as String) as List<dynamic>;
}

void main() {
  test('invite codes identify a host, port and private room', () {
    final invite = LanInvite.tryParse(' 192.168.43.1:43120/ab239z ');
    expect(invite.toString(), '192.168.43.1:43120/AB239Z');
    expect(invite!.endpoint.toString(),
        'ws://192.168.43.1:43120/ws?mode=join&code=AB239Z');
    for (final invalid in [
      '192.168.43.999:43120/AB239Z',
      '127.0.0.1:43120/AB239Z',
      '192.168.43.1:0/AB239Z',
      '192.168.43.1:70000/AB239Z',
      '192.168.43.1:43120/AB010Z',
      '192.168.43.1:43120/AB239Z/more',
    ]) {
      expect(LanInvite.tryParse(invalid), isNull, reason: invalid);
    }
  });

  test('phone host pairs two peers, synchronizes turns, and shuts down',
      () async {
    final interfaces =
        await NetworkInterface.list(type: InternetAddressType.IPv4);
    final address = interfaces.isEmpty
        ? '127.0.0.1'
        : interfaces.first.addresses.first.address;
    final host = await LanHost.bind([address]);
    addTearDown(host.close);

    final owner = connectLanSocket(Uri(
      scheme: 'ws',
      host: '127.0.0.1',
      port: host.port,
      path: '/ws',
      queryParameters: {'mode': 'create'},
    ));
    final ownerInbox = StreamIterator(owner.stream);
    addTearDown(ownerInbox.cancel);

    final waiting = await nextPacket(ownerInbox);
    expect(waiting.first, 'waiting');
    final room = waiting[1] as String;

    final badInvite = LanInvite(address, host.port, 'AAAAAA');
    final wrong = connectLanSocket(badInvite.endpoint);
    final wrongInbox = StreamIterator(wrong.stream);
    addTearDown(wrongInbox.cancel);
    expect(
        await nextPacket(wrongInbox), ['error', 'That room is unavailable.']);

    final invite = LanInvite(address, host.port, room);
    final guest = connectLanSocket(invite.endpoint);
    final guestInbox = StreamIterator(guest.stream);
    addTearDown(guestInbox.cancel);

    expect(await nextPacket(ownerInbox), ['ready', 0, room]);
    expect(await nextPacket(guestInbox), ['ready', 1, room]);

    owner.sink.add(jsonEncode([0, 1, 4]));
    expect(await nextPacket(ownerInbox), [
      'action',
      [0, 1, 4]
    ]);
    expect(await nextPacket(guestInbox), [
      'action',
      [0, 1, 4]
    ]);
    guest.sink.add(jsonEncode([1, 2, 3]));
    expect(await nextPacket(ownerInbox), [
      'action',
      [1, 2, 3]
    ]);
    expect(await nextPacket(guestInbox), [
      'action',
      [1, 2, 3]
    ]);

    final port = host.port;
    await host.close();
    await expectLater(
      Socket.connect(InternetAddress.loopbackIPv4, port),
      throwsA(isA<SocketException>()),
    );
  });
}
