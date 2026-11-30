import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/services/voice_trace.dart';
import 'package:teleprompter_ai/services/wav_pcm_writer.dart';

void main() {
  test('WAV checkpoint tem cabeçalho válido e continua anexando PCM', () async {
    final dir = await Directory.systemTemp.createTemp('flowtext_wav42');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/test.wav';
    final writer = await WavPcmWriter.open(path);
    writer.addPcm(Uint8List.fromList([1, 2, 3, 4]));
    await writer.checkpoint();
    final bytes = await File(path).readAsBytes();
    expect(ByteData.sublistView(bytes).getUint32(40, Endian.little), 4);
    writer.addPcm(Uint8List.fromList([5, 6]));
    await writer.close();
    final restored = await WavPcmWriter.resumeCheckpoint(path, 2);
    restored.addPcm(Uint8List.fromList([7, 8]));
    await restored.close();
    expect((await File(path).readAsBytes()).sublist(44), [1, 2, 3, 4, 7, 8]);
  });

  test('diagnóstico finalizado permanece exportável após nova instância', () async {
    final dir = await Directory.systemTemp.createTemp('flowtext_trace42');
    addTearDown(() => dir.delete(recursive: true));
    final trace = VoiceTrace(directory: dir);
    await trace.start(recordAudio: true);
    trace.beginMicCapture(engine: 'test', sampleRate: 16000);
    trace.addPcm(Uint8List.fromList([1, 2, 3, 4]));
    await trace.stop();
    final restored = VoiceTrace(directory: dir);
    expect(await restored.restore(), true);
    expect(restored.enabled, false);
    expect(restored.hasData, true);
    expect((await File(restored.audioPath!).readAsBytes()).sublist(44), [1, 2, 3, 4]);
    expect(jsonDecode(restored.exportJson())['audio']['sample_count'], 2);
  });
}
