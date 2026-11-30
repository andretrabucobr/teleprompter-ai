/// Avoid speculative model reloads immediately after Android memory pressure.
/// A deliberate Play request always bypasses the cooldown.
class AsrPreloadPolicy {
  AsrPreloadPolicy({this.cooldown = const Duration(seconds: 30),
    DateTime Function()? now}) : _now = now ?? DateTime.now;
  final Duration cooldown;
  final DateTime Function() _now;
  DateTime? _lastPressure;

  void memoryPressure() => _lastPressure = _now();

  bool allows({bool explicitPlay = false}) {
    if (explicitPlay || _lastPressure == null) return true;
    final elapsed = _now().difference(_lastPressure!);
    return elapsed.isNegative || elapsed >= cooldown;
  }
}
