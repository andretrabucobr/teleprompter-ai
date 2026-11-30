/// A proteção atua somente em endpoints vazios do ASR. Não gera palavras,
/// não interfere no VAD visual e não descarta/modifica PCM.
enum AsrEndpointAction { reset, defer }

class AsrEndpointGuard {
  static const double signalRms = .020;
  static const double recentSignalMs = 1200;
  static const double maxDeferralMs = 1600;
  double? _lastSignalMs;
  double? _firstDeferredMs;

  void observe({required double rms, required double audioEndMs}) {
    if (rms >= signalRms) _lastSignalMs = audioEndMs;
  }

  double recentSignalAgeMs(double audioEndMs) =>
      _lastSignalMs == null ? -1 : audioEndMs - _lastSignalMs!;

  AsrEndpointAction decide({required bool hasText, required double audioEndMs}) {
    if (hasText) return AsrEndpointAction.reset;
    final age = recentSignalAgeMs(audioEndMs);
    if (age < 0 || age > recentSignalMs) return AsrEndpointAction.reset;
    _firstDeferredMs ??= audioEndMs;
    if (audioEndMs - _firstDeferredMs! >= maxDeferralMs) return AsrEndpointAction.reset;
    return AsrEndpointAction.defer;
  }

  void clearDeferral() => _firstDeferredMs = null;

  void reset() {
    _lastSignalMs = null;
    _firstDeferredMs = null;
  }
}
