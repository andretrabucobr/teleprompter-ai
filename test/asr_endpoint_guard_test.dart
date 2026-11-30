import 'package:flutter_test/flutter_test.dart';
import 'package:teleprompter_ai/core/asr_endpoint_guard.dart';

void main() {
  test('endpoint vazio no silêncio pode ser encerrado', () {
    final guard = AsrEndpointGuard();
    guard.observe(rms: .008, audioEndMs: 8000);
    expect(guard.decide(hasText: false, audioEndMs: 8000), AsrEndpointAction.reset);
  });
  test('sinal recente protege uma frase ainda sem hipótese', () {
    final guard = AsrEndpointGuard();
    guard.observe(rms: .08, audioEndMs: 4500);
    expect(guard.decide(hasText: false, audioEndMs: 4800), AsrEndpointAction.defer);
    expect(guard.decide(hasText: false, audioEndMs: 5900), AsrEndpointAction.reset);
  });
  test('proteção tem limite mesmo com sinal contínuo', () {
    final guard = AsrEndpointGuard();
    guard.observe(rms: .08, audioEndMs: 1000);
    expect(guard.decide(hasText: false, audioEndMs: 1000), AsrEndpointAction.defer);
    guard.observe(rms: .08, audioEndMs: 2600);
    expect(guard.decide(hasText: false, audioEndMs: 2600), AsrEndpointAction.reset);
  });
  test('endpoint com texto é entregue normalmente', () {
    final guard = AsrEndpointGuard();
    guard.observe(rms: .08, audioEndMs: 1000);
    expect(guard.decide(hasText: true, audioEndMs: 1000), AsrEndpointAction.reset);
  });
  test('reset manual elimina evidência da sessão anterior', () {
    final guard = AsrEndpointGuard();
    guard.observe(rms: .08, audioEndMs: 1000);
    guard.reset();
    expect(guard.decide(hasText: false, audioEndMs: 1000), AsrEndpointAction.reset);
  });
}
