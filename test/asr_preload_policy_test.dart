import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/core/asr_preload_policy.dart';

void main() {
  test('memory pressure defers only speculative reloads for 30 seconds', () {
    var time = DateTime.utc(2026, 11, 30);
    final policy = AsrPreloadPolicy(now: () => time);
    expect(policy.allows(), true);
    policy.memoryPressure();
    expect(policy.allows(), false);
    expect(policy.allows(explicitPlay: true), true);
    time = time.add(const Duration(seconds: 29));
    expect(policy.allows(), false);
    time = time.add(const Duration(seconds: 1));
    expect(policy.allows(), true);
  });
  test('a second pressure event restarts cooldown', () {
    var time = DateTime.utc(2026);
    final policy = AsrPreloadPolicy(now: () => time);
    policy.memoryPressure();
    time = time.add(const Duration(seconds: 25));
    policy.memoryPressure();
    time = time.add(const Duration(seconds: 10));
    expect(policy.allows(), false);
  });
}
