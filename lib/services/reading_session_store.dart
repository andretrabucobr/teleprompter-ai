import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// One private atomic checkpoint; no network and no active hardware state.
class ReadingSessionStore {
  ReadingSessionStore({Directory? directory}) : _directory = directory;
  final Directory? _directory;
  Future<File>? _file;
  Future<void> _tail = Future<void>.value();
  String? _lastJson;

  Future<File> _resolve() => _file ??= () async {
    final dir = _directory ?? await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return File('${dir.path}/reading_session_v1.json');
  }();

  Future<Map<String, dynamic>?> load() async {
    try {
      final file = await _resolve();
      if (!await file.exists()) return null;
      final data = jsonDecode(await file.readAsString());
      if (data is! Map<String, dynamic> || data['schema'] != 1 ||
          data['script'] is! String || (data['script'] as String).length > 100000) return null;
      _lastJson = jsonEncode(data);
      return data;
    } catch (_) { return null; }
  }

  Future<void> save(Map<String, Object?> state) {
    final json = jsonEncode({'schema': 1, ...state});
    if (_lastJson == json) return _tail;
    _lastJson = json;
    final next = _tail.catchError((Object _) {}).then((_) async {
      final file = await _resolve();
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(json, flush: true);
      await tmp.rename(file.path);
    });
    _tail = next;
    return next.catchError((Object e) {
      if (_lastJson == json) _lastJson = null;
      throw e;
    });
  }
}
