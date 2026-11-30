import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/services/reading_session_store.dart';

void main() {
  test('checkpoints sobrevivem à nova instância e preservam a última posição', () async {
    final dir = await Directory.systemTemp.createTemp('flowtext_session_test');
    addTearDown(() => dir.delete(recursive: true));
    final store = ReadingSessionStore(directory: dir);
    await Future.wait([
      store.save({'script': 'um dois três', 'highlight': 0}),
      store.save({'script': 'um dois três', 'highlight': 1, 'fullScreen': true}),
    ]);
    final restored = await ReadingSessionStore(directory: dir).load();
    expect(restored?['script'], 'um dois três');
    expect(restored?['highlight'], 1);
    expect(restored?['fullScreen'], true);
  });

  test('checkpoint corrompido não substitui roteiro válido', () async {
    final dir = await Directory.systemTemp.createTemp('flowtext_session_bad');
    addTearDown(() => dir.delete(recursive: true));
    await File('${dir.path}/reading_session_v1.json').writeAsString('{');
    expect(await ReadingSessionStore(directory: dir).load(), isNull);
  });
}
