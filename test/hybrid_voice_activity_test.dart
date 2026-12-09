import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/core/hybrid_voice_activity.dart';

void main() {
  test('energy remains available until neural result arrives', () {
    final vad = HybridVoiceActivity();
    vad.updateEnergy(true, 100);
    expect(vad.speaking, true);
    expect(vad.source, 'energy_fallback');
    vad.updateNeural(true, 50);
    expect(vad.source, 'neural');
  });

  test('neural speech survives short energy dips', () {
    final vad = HybridVoiceActivity();
    vad.updateEnergy(true, 100);
    vad.updateNeural(true, 100);
    vad.updateEnergy(false, 200);
    expect(vad.speaking, true);
    vad.updateNeural(false, 200);
    expect(vad.speaking, false);
  });

  test('fresh neural silence overrides constant noise after onset grace', () {
    final vad = HybridVoiceActivity();
    vad.updateEnergy(true, 100);
    vad.updateNeural(false, 100);
    expect(vad.source, 'energy_onset');
    vad.updateEnergy(true, 500);
    vad.updateNeural(false, 500);
    expect(vad.speaking, false);
    expect(vad.source, 'neural');
  });

  test('stale neural result falls back; old or future packets are rejected', () {
    final vad = HybridVoiceActivity();
    vad.updateEnergy(false, 100);
    vad.updateNeural(true, 100);
    vad.updateEnergy(false, 800);
    expect(vad.speaking, false);
    expect(vad.source, 'energy_fallback');
    vad.updateNeural(true, 50);
    vad.updateNeural(true, 900);
    expect(vad.speaking, false);
    vad.updateNeural(true, 750);
    expect(vad.speaking, true);
  });

  test('overload disables neural until reset, never blocks energy onset', () {
    final vad = HybridVoiceActivity();
    vad.updateEnergy(false, 100);
    vad.updateNeural(true, 100);
    vad.disableNeural();
    expect(vad.speaking, false);
    vad.updateEnergy(true, 200);
    expect(vad.speaking, true);
    expect(vad.source, 'energy_fallback');
    vad.reset();
    expect(vad.speaking, false);
    vad.updateEnergy(false, 100);
    vad.updateNeural(true, 100);
    expect(vad.source, 'neural');
  });
}
