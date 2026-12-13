import 'package:web/web.dart' as web;

const _prefix = 'wallrace.replay.v1.';

Future<List<String>> readReplays() async {
  final storage = web.window.localStorage;
  return [
    for (var i = 0; i < storage.length; i++)
      if (storage.key(i) case final key? when key.startsWith(_prefix))
        if (storage.getItem(key) case final replay?) replay,
  ];
}

Future<void> writeReplay(String id, String replay) async {
  web.window.localStorage.setItem(_prefix + id, replay);
}

Future<void> deleteReplay(String id) async {
  web.window.localStorage.removeItem(_prefix + id);
}
