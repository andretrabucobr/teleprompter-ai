import 'dart:math' as math;

/// Interpolação visual somente até um destino confirmado pelo ASR.
/// Não estima palavras, não modifica o cursor e não ultrapassa o destino.
class VoiceScrollMotion {
  static double step({
    required double current,
    required double target,
    required double seconds,
    required double viewport,
  }) {
    final distance = target - current;
    if (distance.abs() <= .5) return target;
    final dt = seconds.clamp(0.0, .05).toDouble();
    // Pequenos deslocamentos continuam suaves; alvos maiores alcançam
    // a região de leitura mais cedo, sem alterar o cursor nem ultrapassar.
    final relativeDistance = (distance.abs() / math.max(1.0, viewport)).clamp(0.0, 1.0).toDouble();
    final tau = .14 - .035 * relativeDistance;
    final factor = 1 - math.exp(-dt / tau);
    final maxStep = math.max(80.0, viewport * 1.6) * dt;
    final delta = (distance * factor).clamp(-maxStep, maxStep).toDouble();
    return current + delta;
  }
}
