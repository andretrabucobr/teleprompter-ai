import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/core/speech_activity_gate.dart';

Uint8List syntheticPcm(double amplitude, int frames) {
  final out = Uint8List(frames * SpeechActivityGate.samplesPerFrame * 2);
  final data = ByteData.sublistView(out);
  final value = (amplitude * 32767).toInt();
  for (var i = 0; i < frames * SpeechActivityGate.samplesPerFrame; i++) {
    // Alternar o sinal mantém RMS previsível sem precisar de áudio real.
    data.setInt16(i * 2, i.isEven ? value : -value, Endian.little);
  }
  return out;
}

void main() {
  test('silêncio não dispara reconhecimento de fala', () {
    final gate = SpeechActivityGate();
    gate.addPcm(syntheticPcm(0, 120));
    expect(gate.isCalibrated, isTrue);
    expect(gate.recentSpeech, isFalse);
    expect(gate.hasNewSpeech, isFalse);
  });

  test('fala simulada habilita decodificação e reset não mantém voz velha', () {
    final gate = SpeechActivityGate();
    gate.addPcm(syntheticPcm(0, 20));
    gate.addPcm(syntheticPcm(.025, 30));
    expect(gate.recentSpeech, isTrue);
    expect(gate.hasNewSpeech, isTrue);
    gate.markDecoded();
    expect(gate.hasNewSpeech, isFalse);
    gate.reset();
    expect(gate.recentSpeech, isFalse);
    expect(gate.isCalibrated, isFalse);
  });

  test('fala de volume baixo é detectada depois de calibrar silêncio', () {
    final gate = SpeechActivityGate();
    gate.addPcm(syntheticPcm(0, 60));
    expect(gate.isCalibrated, isTrue);
    gate.addPcm(syntheticPcm(.0042, 14));
    expect(gate.recentSpeech, isTrue);
    expect(gate.hasNewSpeech, isTrue);
  });

  test('ruído ambiente contínuo não é confundido com fala', () {
    final gate = SpeechActivityGate();
    gate.addPcm(syntheticPcm(.006, 60));
    expect(gate.isCalibrated, isTrue);
    expect(gate.currentlySpeaking, isFalse);
    expect(gate.recentSpeech, isFalse);
    expect(gate.hasNewSpeech, isFalse);
  });

  test('fala que começa antes da calibração tem caminho de início rápido', () {
    final gate = SpeechActivityGate(minimumSpeechFrames: 2);
    gate.addPcm(syntheticPcm(.025, 2));
    expect(gate.currentlySpeaking, isTrue);
    expect(gate.hasRecentSpeechEvidence, isTrue);
  });

  test('pausa de três segundos encerra fala mesmo com ruído de fundo', () {
    final gate = SpeechActivityGate(minimumSpeechFrames: 2);
    gate.addPcm(syntheticPcm(.006, 60));
    gate.addPcm(syntheticPcm(.025, 30));
    expect(gate.currentlySpeaking, isTrue);
    gate.addPcm(syntheticPcm(.006, 150));
    expect(gate.currentlySpeaking, isFalse);
    expect(gate.hasRecentSpeechEvidence, isFalse);
    expect(gate.recentSpeech, isFalse);
  });

  test('sinal de fala ao vivo para o avanço antecipado no silêncio', () {
    final gate = SpeechActivityGate();
    gate.addPcm(syntheticPcm(0, 30));
    expect(gate.currentlySpeaking, isFalse);
    gate.addPcm(syntheticPcm(.025, 14));
    expect(gate.currentlySpeaking, isTrue);
    gate.addPcm(syntheticPcm(0, 24));
    expect(gate.currentlySpeaking, isFalse);
  });

  test('voz antiga expira durante pausa longa', () {
    final gate = SpeechActivityGate();
    gate.addPcm(syntheticPcm(0, 20));
    gate.addPcm(syntheticPcm(.025, 30));
    gate.addPcm(syntheticPcm(0, 140));
    expect(gate.recentSpeech, isFalse);
  });
  test('ruído alto após zeros iniciais não mantém fala indefinidamente', () {
    final gate = SpeechActivityGate(minimumSpeechFrames: 2);
    gate.addPcm(syntheticPcm(0, 12));
    gate.addPcm(syntheticPcm(.022, 160));
    expect(gate.noiseFloorRms, greaterThan(.012));
    expect(gate.currentlySpeaking, isFalse);
    gate.addPcm(syntheticPcm(.08, 20));
    expect(gate.currentlySpeaking, isTrue);
    gate.addPcm(syntheticPcm(.022, 100));
    expect(gate.currentlySpeaking, isFalse);
  });

  test('ruído moderado com oscilação contínua não sustenta fala indefinida', () {
    final gate = SpeechActivityGate(minimumSpeechFrames: 2, silenceHangoverFrames: 22);
    gate.addPcm(syntheticPcm(0, 12));
    for (var i = 0; i < 80; i++) {
      gate.addPcm(syntheticPcm(.007, 1));
      gate.addPcm(syntheticPcm(.008, 1));
      gate.addPcm(syntheticPcm(.009, 1));
    }
    expect(gate.currentlySpeaking, isFalse);
    gate.addPcm(syntheticPcm(.05, 20));
    expect(gate.currentlySpeaking, isTrue);
    for (var i = 0; i < 60; i++) {
      gate.addPcm(syntheticPcm(.007, 1));
      gate.addPcm(syntheticPcm(.008, 1));
      gate.addPcm(syntheticPcm(.009, 1));
    }
    expect(gate.currentlySpeaking, isFalse);
  });

}
