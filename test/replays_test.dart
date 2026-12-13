import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallrace/game.dart';
import 'package:wallrace/replays.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a replay reconstructs the wall inventory, turn, and Blitz result', () {
    final replay = MatchReplay(
      label: 'Blitz duel',
      centerRush: false,
      actions: [(kind: ActionKind.horizontal, row: 2, col: 3), moveTo(67)],
      timedOutPlayer: 0,
    );
    final decoded = MatchReplay.decode(replay.encode())!;
    expect(decoded.id, replay.id);
    final frames = decoded.frames();
    expect(frames[0].stock, [10, 10]);
    expect(frames[1].stock, [9, 10]);
    expect(frames[1].walls, hasLength(1));
    expect(frames[2].positions, [4, 67]);
    expect(frames.last.winner, 1);
    expect(MatchReplay.decode('broken'), isNull);
    expect(
      MatchReplay.decode(
          MatchReplay(label: 'Duel', centerRush: false, actions: []).encode()),
      isNull,
    );
  });

  test(
      'the library reloads saved matches, skips corrupt data, and deletes a replay',
      () async {
    final backing = <String, String>{'bad': 'broken'};
    const channel = MethodChannel('wallrace/replays');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'list':
          return backing.values.toList();
        case 'save':
          final arguments = call.arguments as List;
          backing[arguments[0] as String] = arguments[1] as String;
        case 'delete':
          backing.remove(call.arguments as String);
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final replay = MatchReplay(
        label: 'Blitz duel', centerRush: false, actions: [], timedOutPlayer: 0);
    await ReplayStore().save(replay);
    final reopened = await ReplayStore().load();
    expect(reopened.single.id, replay.id);
    await ReplayStore().remove(reopened.single);
    expect(await ReplayStore().load(), isEmpty);
  });
}
