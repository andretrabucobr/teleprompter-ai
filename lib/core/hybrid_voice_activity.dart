/// Fuses time-stamped neural VAD with the immediate PCM energy detector.
/// No audio is discarded and no cursor is predicted. Neural silence is
/// authoritative only while its audio-clock observation is fresh.
class HybridVoiceActivity {
  static const double maxNeuralAgeMs = 650;
  static const double onsetGraceMs = 350;
  bool _energy = false;
  bool? _neural;
  double? _neuralAt;
  double? _energyOnset;
  double _audioMs = 0;
  bool _disabled = false;

  bool get neuralFresh => !_disabled && _neuralAt != null &&
      _audioMs >= _neuralAt! && _audioMs - _neuralAt! <= maxNeuralAgeMs;
  String get source {
    if (!neuralFresh) return 'energy_fallback';
    if (_neural == false && _energy && _energyOnset != null &&
        _audioMs - _energyOnset! <= onsetGraceMs) return 'energy_onset';
    return 'neural';
  }
  bool get speaking => source == 'neural' ? _neural! : _energy;

  void updateEnergy(bool speaking, double audioMs) {
    if (!audioMs.isFinite || audioMs < _audioMs) return;
    _audioMs = audioMs;
    if (speaking && !_energy) _energyOnset = audioMs;
    _energy = speaking;
  }

  void updateNeural(bool speaking, double audioMs) {
    if (_disabled || !audioMs.isFinite || audioMs < 0 ||
        audioMs > _audioMs || (_neuralAt != null && audioMs < _neuralAt!)) return;
    _neural = speaking;
    _neuralAt = audioMs;
  }

  void disableNeural() { _disabled = true; }

  void reset() {
    _energy = false;
    _neural = null;
    _neuralAt = null;
    _energyOnset = null;
    _audioMs = 0;
    _disabled = false;
  }
}
