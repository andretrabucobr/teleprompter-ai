import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/core/voice_scroll_motion.dart';

void main() {
  test('linha avança suavemente, sem ultrapassar destino confirmado', () {
    var pos = 0.0;
    for (var i = 0; i < 120; i++) {
      final next = VoiceScrollMotion.step(current: pos, target: 54, seconds: 1/60, viewport: 400);
      expect(next, inInclusiveRange(pos, 54.0));
      if (i == 0) expect(next, lessThan(10));
      pos = next;
    }
    expect(pos, 54);
  });
  test('mudança de destino conserva posição e limita passo', () {
    final a = VoiceScrollMotion.step(current: 10, target: 54, seconds: 1/60, viewport: 400);
    final b = VoiceScrollMotion.step(current: a, target: 300, seconds: 1/60, viewport: 400);
    expect(b, greaterThan(a));
    expect(b-a, lessThanOrEqualTo(400*1.6/60 + .00001));
    expect(VoiceScrollMotion.step(current: 300, target: 300, seconds: 1/60, viewport: 400), 300);
  });
  test('rolagem chega perto da linha em menos de meio segundo', () {
    var position = 0.0;
    for (var i = 0; i < 30; i++) {
      position = VoiceScrollMotion.step(current: position, target: 54, seconds: 1/60, viewport: 400);
    }
    expect(position, greaterThan(51));
    expect(position, lessThanOrEqualTo(54));
  });

}
