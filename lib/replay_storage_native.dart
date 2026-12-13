import 'package:flutter/services.dart';

const _channel = MethodChannel('wallrace/replays');

Future<List<String>> readReplays() async =>
    await _channel.invokeListMethod<String>('list') ?? [];

Future<void> writeReplay(String id, String replay) =>
    _channel.invokeMethod<void>('save', [id, replay]);

Future<void> deleteReplay(String id) =>
    _channel.invokeMethod<void>('delete', id);
