import 'dart:collection';
import 'dart:convert';
import 'dart:developer' show Timeline;
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'wav_pcm_writer.dart';

/// Local, opt-in diagnostic buffer. Audio is saved only after explicit consent.
final voiceTrace = VoiceTrace();

class VoiceTrace {
  VoiceTrace({this.capacity = 30000, Directory? directory})
      : _directory = directory, assert(capacity > 0);
  final Directory? _directory;
  Future<Directory>? _folderFuture;
  Future<void>? _saving;
  int _lastSavedCount = -1;
  int _captureSequence = 0;
  bool _finalizing = false;

  Future<Directory> _folder() => _folderFuture ??= () async {
    final base = _directory ?? await getApplicationSupportDirectory();
    return Directory('${base.path}/flowtext_diagnostic_v42').create(recursive: true);
  }();

  /// Periodic checkpoint in private storage. The JSON is published only
  /// after the corresponding WAV bytes and header have been flushed.
  Future<void> checkpoint({bool force = false}) async {
    if (!hasData || _finalizing) return;
    // Multiple lifecycle events can arrive together. Recheck ownership
    // after every await so only one writer can touch checkpoint.json.tmp.
    while (_saving != null) {
      if (!force) return;
      final previous = _saving!;
      try { await previous; } catch (_) { /* retry below */ }
      if (identical(_saving, previous)) _saving = null;
    }
    if (_finalizing || (!force && _lastSavedCount == count + _dropped)) return;
    final savedCount = count + _dropped;
    final snapshot = _exportData();
    snapshot['active'] = enabled;
    snapshot['capture_sequence'] = _captureSequence;
    snapshot['capture_active'] = _captureSession;
    final writer = _audioWriter;
    final flush = writer?.checkpoint();
    final pending = () async {
      if (flush != null) await flush;
      final dir = await _folder();
      final file = File('${dir.path}/checkpoint.json');
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(snapshot), flush: true);
      await tmp.rename(file.path);
      _lastSavedCount = savedCount;
    }();
    _saving = pending;
    try { await pending; }
    finally { if (identical(_saving, pending)) _saving = null; }
  }

  /// Recover a stopped or interrupted diagnostic. Never open a microphone.
  /// Active diagnostics resume collecting only when the user presses Play.
  Future<bool> restore() async {
    if (hasData || enabled) return false;
    final dir = await _folder();
    final file = File('${dir.path}/checkpoint.json');
    if (!await file.exists()) return false;
    final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    if (data['schema'] != 1 || data['build'] != '0.10.0+42') return false;
    final events = (data['events'] as List).cast<Map<String, dynamic>>();
    if (events.isEmpty) return false;
    _startedAt = data['started_utc'] as String?;
    final overflow = events.length > capacity ? events.length - capacity : 0;
    _events.addAll(events.skip(overflow));
    _dropped = ((data['dropped_events'] as int?) ?? 0) + overflow;
    final lastTime = (_events.last['t_us'] as num).toInt();
    _originUs = Timeline.now - lastTime - 1;
    _captureSequence = (data['capture_sequence'] as int?) ?? 0;
    _captureSession = 0;
    final audio = data['audio'] as Map<String, dynamic>?;
    final active = data['active'] == true;
    if (audio != null) {
      _audioSamples = (audio['sample_count'] as int).clamp(0, _maxAudioSamples).toInt();
      _audioTruncated = audio['truncated'] == true;
      _audioPath = '${dir.path}/flowtext_build42_audio.wav';
      if (await File(_audioPath!).exists()) {
        try {
          // Even a finalized checkpoint may have a partial trailing write.
          final writer = await WavPcmWriter.resumeCheckpoint(_audioPath!, _audioSamples);
          if (active) { _audioWriter = writer; }
          else { await writer.close(); }
        } catch (_) {
          _audioPath = null;
          _audioSamples = 0;
          _audioWriteFailed = true;
        }
      } else { _audioPath = null; _audioSamples = 0; }
    }
    enabled = active;
    recordAudio = active && _audioWriter != null;
    if (enabled) {
      final interruptedCapture = data['capture_active'] as int? ?? 0;
      if (interruptedCapture > 0) {
        add('mic_capture_stop', {
          'capture_session': interruptedCapture,
          'reason': 'process_recovered',
          'audio_sample_end': _audioSamples,
        });
      }
      add('trace_recovered', {'clock_discontinuity': true,
        'audio_sample_start': _audioSamples, 'capture_sequence': _captureSequence,
        'audio_available': _audioPath != null});
    }
    _lastSavedCount = -1;
    return true;
  }
  final int capacity;
  final _events = ListQueue<Map<String, Object?>>();
  bool enabled = false;
  bool recordAudio = false;
  int _originUs = 0;
  int _dropped = 0;
  String? _startedAt;
  int _audioSamples = 0;
  int _captureSession = 0;
  bool _audioTruncated = false;
  bool _audioWriteFailed = false;
  bool _audioLimitNotified = false;
  WavPcmWriter? _audioWriter;
  String? _audioPath;

  static const int _sampleRate = 16000;
  static const int _maxAudioSamples = _sampleRate * 240;

  bool get hasData => _events.isNotEmpty;
  int get count => _events.length;
  String? get audioPath => _audioPath;

  Future<void> start({required bool recordAudio}) async {
    if (enabled || _audioWriter != null) {
      throw StateError('Diagnóstico já está ativo.');
    }
    while (_saving != null) {
      final previous = _saving!;
      try { await previous; } catch (_) { /* new trace can still start */ }
      if (identical(_saving, previous)) _saving = null;
    }
    final folder = await _folder();
    final old = File('${folder.path}/checkpoint.json');
    if (await old.exists()) await old.delete();
    if (_audioPath != null) {
      try { await File(_audioPath!).delete(); } catch (_) {}
    }
    _audioPath = null;
    _audioSamples = 0;
    _captureSession = 0;
    _captureSequence = 0;
    _lastSavedCount = -1;
    _audioTruncated = false;
    _audioWriteFailed = false;
    _audioLimitNotified = false;
    this.recordAudio = recordAudio;

    _events.clear();
    _dropped = 0;
    _originUs = Timeline.now;
    _startedAt = DateTime.now().toUtc().toIso8601String();

    if (recordAudio) {
      _audioPath = '${folder.path}/flowtext_build42_audio.wav';
      try {
        if (await File(_audioPath!).exists()) await File(_audioPath!).delete();
        _audioWriter = await WavPcmWriter.open(_audioPath!, sampleRate: _sampleRate);
      } catch (_) {
        _audioPath = null;
        this.recordAudio = false;
        rethrow;
      }
    }

    enabled = true;
    add('trace_start', {
      'build': '0.10.0+42',
      'os': Platform.operatingSystem,
      'os_version': Platform.operatingSystemVersion,
      'logical_processors': Platform.numberOfProcessors,
      'clock': 'Dart Timeline.now; microseconds',
      'record_audio': recordAudio,
      'audio_format': recordAudio ? 'WAV PCM16 mono 16000 Hz; exact PCM chunks passed to Nemotron' : null,
      'token_boundary_format': 'whitespace-prefixed sherpa tokens and SentencePiece ▁ markers',
      'audio_max_seconds': recordAudio ? 240 : null,
    });
    await checkpoint(force: true);
  }

  void add(String event, [Map<String, Object?> fields = const {}]) {
    if (!enabled) return;
    if (_events.length >= capacity) {
      _events.removeFirst();
      _dropped++;
    }
    _events.addLast({
      't_us': Timeline.now - _originUs,
      'event': event,
      ...fields,
    });
  }

  void beginMicCapture({required String engine, required int sampleRate}) {
    if (!enabled) return;
    _captureSession = ++_captureSequence;
    add('mic_capture_start', {
      'capture_session': _captureSession,
      'engine': engine,
      'sample_rate': sampleRate,
      'audio_sample_start': _audioSamples,
    });
  }

  void endMicCapture({String reason = 'stop'}) {
    if (!enabled || _captureSession == 0) return;
    add('mic_capture_stop', {
      'capture_session': _captureSession,
      'reason': reason,
      'audio_sample_end': _audioSamples,
    });
    _captureSession = 0;
  }

  /// Saves the exact PCM16 bytes forwarded to the active ASR worker.
  /// Pauses are omitted from the WAV; JSON timestamps retain those gaps.
  void addPcm(Uint8List bytes) {
    if (!enabled || !recordAudio || _audioWriter == null || bytes.isEmpty) return;
    final evenBytes = bytes.lengthInBytes - (bytes.lengthInBytes % 2);
    if (evenBytes == 0) return;
    final availableSamples = _maxAudioSamples - _audioSamples;
    if (availableSamples <= 0) {
      _markAudioLimit();
      return;
    }
    final inputSamples = evenBytes ~/ 2;
    final keptSamples = inputSamples < availableSamples ? inputSamples : availableSamples;
    final keptBytes = keptSamples * 2;
    final pcm = keptBytes == bytes.lengthInBytes
        ? bytes
        : Uint8List.sublistView(bytes, 0, keptBytes);
    final sampleStart = _audioSamples;
    try {
      _audioWriter!.addPcm(pcm);
      _audioSamples += keptSamples;
      add('audio_pcm_chunk', {
        'capture_session': _captureSession,
        'sample_start': sampleStart,
        'sample_count': keptSamples,
        'audio_start_ms': sampleStart * 1000 / _sampleRate,
        'audio_end_ms': _audioSamples * 1000 / _sampleRate,
      });
      if (keptSamples < inputSamples) {
        _audioTruncated = true;
        _markAudioLimit();
      }
    } catch (e) {
      _audioWriteFailed = true;
      recordAudio = false;
      add('audio_write_error', {'message': '$e'});
    }
  }

  void _markAudioLimit() {
    _audioTruncated = true;
    if (_audioLimitNotified) return;
    _audioLimitNotified = true;
    add('audio_limit_reached', {'max_seconds': 240, 'sample_count': _audioSamples});
  }

  Future<void> stop() async {
    if (_finalizing || (!enabled && _audioWriter == null)) return;
    _finalizing = true;
    while (_saving != null) {
      final previous = _saving!;
      try { await previous; } catch (_) { /* still finalize local audio */ }
      if (identical(_saving, previous)) _saving = null;
    }
    if (_captureSession != 0) endMicCapture(reason: 'diagnostic_finished');
    final writer = _audioWriter;
    _audioWriter = null;
    if (writer != null) {
      try {
        await writer.close();
        if (_audioWriteFailed) {
          add('audio_finalize_error', {'message': 'Falha na escrita PCM; WAV descartado.'});
          try { await File(_audioPath!).delete(); } catch (_) {}
          _audioPath = null;
        } else {
          add('audio_finalized', {
            'sample_count': _audioSamples,
            'duration_ms': _audioSamples * 1000 / _sampleRate,
            'truncated': _audioTruncated,
            'file': 'flowtext_build42_audio.wav',
          });
        }
      } catch (e) {
        add('audio_finalize_error', {'message': '$e'});
        try { if (_audioPath != null) await File(_audioPath!).delete(); } catch (_) {}
        _audioPath = null;
      }
    }
    add('trace_stop', {
      'audio_sample_count': _audioSamples,
      'audio_truncated': _audioTruncated,
      'audio_available': _audioPath != null,
    });
    enabled = false;
    recordAudio = false;
    _finalizing = false;
    await checkpoint(force: true);
  }

  String exportJson() => const JsonEncoder.withIndent('  ').convert(_exportData());

  Map<String, Object?> _exportData() => {
    'schema': 1,
    'build': '0.10.0+42',
    'started_utc': _startedAt,
    'timeline_origin_us': _originUs,
    'dropped_events': _dropped,
    'audio': _audioPath == null ? null : {
      'file': 'flowtext_build42_audio.wav',
      'format': 'PCM16 mono 16000 Hz',
      'sample_count': _audioSamples,
      'duration_ms': _audioSamples * 1000 / _sampleRate,
      'truncated': _audioTruncated,
      'mapping': 'audio_pcm_chunk.sample_start/sample_count and event t_us map WAV samples to trace clock; pauses are omitted and capture sessions are identified by capture_session',
    },
    'contains': 'script, ASR hypotheses, timing events and optional local PCM WAV; shared only after user export',
    'events': _events.toList(),
  };
}
