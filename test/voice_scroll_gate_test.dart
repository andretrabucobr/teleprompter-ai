import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/core/voice_scroll_gate.dart';

void main() {
  final t0 = DateTime.utc(2026, 11, 1, 12);

  test('nenhum resultado move o texto antes de a voz começar', () {
    final gate = VoiceScrollGate();
    expect(gate.decide(hasActivityDetector: true, at: t0),
        VoiceScrollDecision.ignore);
    gate.onSpeechActivity(false, at: t0);
    expect(gate.decide(hasActivityDetector: true, at: t0),
        VoiceScrollDecision.ignore);
  });

  test('primeira evidência PCM permite destaque sem rolagem antes do VAD', () {
    final gate = VoiceScrollGate();
    expect(gate.decide(hasActivityDetector: true, initialSpeechEvidence: true, at: t0),
        VoiceScrollDecision.highlightOnly);
    expect(gate.isSpeaking, isFalse);
    gate.onSpeechActivity(true, at: t0);
    expect(gate.decide(hasActivityDetector: true, at: t0), VoiceScrollDecision.advance);
  });

  test('ao falar o reconhecimento pode avançar; silêncio congela a tela', () {
    final gate = VoiceScrollGate();
    gate.onSpeechActivity(true, at: t0);
    expect(gate.decide(hasActivityDetector: true, at: t0),
        VoiceScrollDecision.advance);
    gate.onSpeechActivity(false, at: t0.add(const Duration(seconds: 1)));
    expect(gate.isSpeaking, isFalse);
    final correction = gate.decide(hasActivityDetector: true,
        at: t0.add(const Duration(milliseconds: 1400)));
    expect(correction, VoiceScrollDecision.highlightOnly);
    gate.onConfirmed(correction);
    // Replicações do ASR (inclusive finais) não disparam novas rolagens.
    expect(gate.decide(hasActivityDetector: true,
        at: t0.add(const Duration(milliseconds: 1450))),
        VoiceScrollDecision.ignore);
  });

  test('não aceita resultados muito atrasados ou após nova pausa', () {
    final gate = VoiceScrollGate();
    gate.onSpeechActivity(true, at: t0);
    gate.onSpeechActivity(false, at: t0.add(const Duration(seconds: 1)));
    expect(gate.decide(hasActivityDetector: true,
        at: t0.add(const Duration(milliseconds: 2000))),
        VoiceScrollDecision.ignore);
    gate.onSpeechActivity(true, at: t0.add(const Duration(seconds: 3)));
    expect(gate.decide(hasActivityDetector: true,
        at: t0.add(const Duration(seconds: 3))),
        VoiceScrollDecision.advance);
  });

  test('primeira hipótese tardia não é perdida, nem move viewport', () {
    final gate = VoiceScrollGate();
    gate.onSpeechActivity(true, at: t0);
    gate.onSpeechActivity(false, at: t0.add(const Duration(seconds: 1)));
    final decision = gate.decide(hasActivityDetector: true,
        allowFirstLateHighlight: true, at: t0.add(const Duration(milliseconds: 2500)));
    expect(decision, VoiceScrollDecision.highlightOnly);
    gate.onConfirmed(decision);
    expect(gate.decide(hasActivityDetector: true, allowFirstLateHighlight: true,
        at: t0.add(const Duration(milliseconds: 2600))), VoiceScrollDecision.ignore);
  });

  test('primeira hipótese com atraso de 22 segundos recebe apenas um destaque', () {
    final gate = VoiceScrollGate();
    gate.onSpeechActivity(true, at: t0);
    gate.onSpeechActivity(false, at: t0.add(const Duration(seconds: 1)));
    final decision = gate.decide(
      hasActivityDetector: true,
      allowFirstLateHighlight: true,
      at: t0.add(const Duration(seconds: 23)),
    );
    expect(decision, VoiceScrollDecision.highlightOnly);
    gate.onConfirmed(decision);
    expect(gate.decide(
      hasActivityDetector: true,
      allowFirstLateHighlight: true,
      at: t0.add(const Duration(seconds: 24)),
    ), VoiceScrollDecision.ignore);
  });

  test('primeira hipótese além da janela de 30 segundos é descartada', () {
    final gate = VoiceScrollGate();
    gate.onSpeechActivity(true, at: t0);
    gate.onSpeechActivity(false, at: t0.add(const Duration(seconds: 1)));
    expect(gate.decide(
      hasActivityDetector: true,
      allowFirstLateHighlight: true,
      at: t0.add(const Duration(seconds: 32)),
    ), VoiceScrollDecision.ignore);
  });

  test('recomeço limpa a autorização de resultados antigos', () {
    final gate = VoiceScrollGate();
    gate.onSpeechActivity(true, at: t0);
    gate.reset();
    expect(gate.decide(hasActivityDetector: true, at: t0),
        VoiceScrollDecision.ignore);
  });

  test('ASR nativo continua possível como fallback sem VAD PCM', () {
    final gate = VoiceScrollGate();
    expect(gate.decide(hasActivityDetector: false, at: t0),
        VoiceScrollDecision.advance);
  });
  test('final cumulativa completa parcial durante pausa sem rolar', () {
    final gate = VoiceScrollGate();
    gate.onSpeechActivity(true, at: t0);
    gate.onSpeechActivity(false, at: t0);
    final partial = gate.decide(hasActivityDetector: true, at: t0.add(const Duration(milliseconds: 20)));
    expect(partial, VoiceScrollDecision.highlightOnly);
    gate.onConfirmed(partial);
    final finalResult = gate.decide(hasActivityDetector: true, isFinal: true, at: t0.add(const Duration(milliseconds: 1140)));
    expect(finalResult, VoiceScrollDecision.highlightOnly);
    gate.onFinal(finalResult);
    expect(gate.decide(hasActivityDetector: true, isFinal: true, at: t0.add(const Duration(milliseconds: 1200))), VoiceScrollDecision.ignore);
    expect(gate.isSpeaking, isFalse);
  });

  test('final tardia duplicada é ignorada mesmo sem novo destaque', () {
    final gate = VoiceScrollGate();
    gate.onSpeechActivity(true, at: t0);
    gate.onSpeechActivity(false, at: t0);
    final result = gate.decide(hasActivityDetector: true, isFinal: true, at: t0.add(const Duration(milliseconds: 100)));
    expect(result, VoiceScrollDecision.highlightOnly);
    gate.onFinal(result);
    expect(gate.decide(hasActivityDetector: true, isFinal: true, initialSpeechEvidence: true,
        at: t0.add(const Duration(milliseconds: 200))), VoiceScrollDecision.ignore);
  });
}
