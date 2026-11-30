import 'dart:math' as math;
import 'dart:typed_data';

/// Detector adaptativo de atividade de fala para PCM16 mono a 16 kHz.
///
/// Calibra o ruído ambiente em janelas de 20 ms, usa histerese e encerra a
/// fala após um período contínuo abaixo do limiar. Uma via de início rápido
/// evita atrasar vozes claramente acima do ruído durante a calibração.
///
/// É um VAD leve por energia, não um classificador neural: ruído muito alto
/// ou fala mais baixa que o ruído ainda exigem validação no dispositivo.
class SpeechActivityGate {
  SpeechActivityGate({
    this.minimumSpeechFrames = 4,
    this.silenceHangoverFrames = 15,
    this.earlySpeechThresholdRms = .012,
  })  : assert(minimumSpeechFrames > 0),
        assert(silenceHangoverFrames > 0),
        assert(earlySpeechThresholdRms > 0);

  final int minimumSpeechFrames;
  final int silenceHangoverFrames;
  final double earlySpeechThresholdRms;

  static const int sampleRate = 16000;
  static const int samplesPerFrame = 320; // 20 ms
  static const int historyFrames = 300; // 6 s
  static const int calibrationFrames = 12; // 240 ms
  static const double _provisionalReleaseRms = .008;

  final List<int> _history = List<int>.filled(historyFrames, 0);
  final List<double> _calibration = <double>[];
  final List<double> _ambientWindow = <double>[];
  int _historyCursor = 0;
  int _speechFrames = 0;
  int _newSpeechFrames = 0;
  int _frameCount = 0;
  int _lastSpeechFrame = -100000;
  int _frameSamples = 0;
  double _squareSum = 0;
  double _noiseFloor = .0012;
  double _lastRms = 0;
  bool _calibrated = false;
  bool _active = false;
  int _speechRun = 0;
  int _earlySpeechRun = 0;
  int _silenceRun = 0;

  int get newSpeechFrames => _newSpeechFrames;
  int get recentSpeechFrames => _speechFrames;
  bool get isCalibrated => _calibrated;
  bool get currentlySpeaking => _active;
  double get lastRms => _lastRms;
  double get noiseFloorRms => _noiseFloor;
  int get consecutiveSpeechFrames => _speechRun;
  int get consecutiveSilenceFrames => _silenceRun;
  int get lastSpeechAgeMs =>
      _lastSpeechFrame < 0 ? -1 : (_frameCount - _lastSpeechFrame) * 20;

  double get onsetThresholdRms =>
      math.max(.0030, _noiseFloor * 1.30).toDouble();
  double get releaseThresholdRms =>
      math.max(.0022, _noiseFloor * 1.12).toDouble();
  double get thresholdRms =>
      _active ? releaseThresholdRms : onsetThresholdRms;

  bool get recentSpeech =>
      _speechFrames >= 8 && (_frameCount - _lastSpeechFrame) < 110;

  bool get justPaused {
    final age = _frameCount - _lastSpeechFrame;
    return age >= 23 && age <= 70;
  }

  bool get hasNewSpeech => _newSpeechFrames >= 7;

  /// Evidência recente para aceitar uma hipótese atrasada sem iniciar rolagem.
  bool get hasRecentSpeechEvidence =>
      _frameCount - _lastSpeechFrame <= 20;

  void addPcm(Uint8List bytes) {
    final pcm = ByteData.sublistView(bytes);
    for (var i = 0; i + 1 < pcm.lengthInBytes; i += 2) {
      final sample = pcm.getInt16(i, Endian.little) / 32768.0;
      _squareSum += sample * sample;
      _frameSamples++;
      if (_frameSamples == samplesPerFrame) {
        _recordFrame(math.sqrt(_squareSum / samplesPerFrame));
        _frameSamples = 0;
        _squareSum = 0;
      }
    }
  }

  void _recordFrame(double rms) {
    _lastRms = rms;
    _frameCount++;
    _observeAmbient(rms);

    if (!_calibrated) {
      if (_active) {
        _recordProvisionalActiveFrame(rms);
      } else if (rms >= earlySpeechThresholdRms) {
        _earlySpeechRun++;
        _speechRun = _earlySpeechRun;
        _pushHistory(0);
        if (_earlySpeechRun >= minimumSpeechFrames) {
          _activate();
        }
      } else {
        _earlySpeechRun = 0;
        _speechRun = 0;
        _calibration.add(rms);
        _pushHistory(0);
      }

      // Só calibra com quadros que não dispararam a via de fala rápida.
      // Se a pessoa começar falando alto, a calibração continua após a pausa.
      if (!_active && _calibration.length >= calibrationFrames) {
        final nonzero = _calibration.where((value) => value >= .0002).toList();
        // Os primeiros quadros PCM podem ser zeros de inicialização.
        final baseline = nonzero.length >= 6 ? nonzero : _calibration;
        _noiseFloor = _percentile(baseline, .35)
            .clamp(.0001, .035)
            .toDouble();
        _calibration.clear();
        _calibrated = true;
      }
      return;
    }

    _recordCalibratedFrame(rms);
  }

  void _recordProvisionalActiveFrame(double rms) {
    if (rms >= _provisionalReleaseRms) {
      _silenceRun = 0;
      _lastSpeechFrame = _frameCount;
      _newSpeechFrames++;
      _pushHistory(1);
      return;
    }

    _silenceRun++;
    _pushHistory(0);
    if (_silenceRun >= silenceHangoverFrames) {
      _active = false;
      _speechRun = 0;
      _earlySpeechRun = 0;
      _silenceRun = 0;
    }
  }

  void _recordCalibratedFrame(double rms) {
    final candidate = rms >= thresholdRms;
    if (_active) {
      if (candidate) {
        _silenceRun = 0;
        _lastSpeechFrame = _frameCount;
        _newSpeechFrames++;
        _pushHistory(1);
      } else {
        _silenceRun++;
        _pushHistory(0);
        if (_silenceRun >= silenceHangoverFrames) {
          _active = false;
          _speechRun = 0;
          _silenceRun = 0;
        }
      }
      return;
    }

    if (candidate) {
      _speechRun++;
      _pushHistory(0);
      if (_speechRun >= minimumSpeechFrames) {
        _activate();
      }
    } else {
      _speechRun = 0;
      _silenceRun = 0;
      _updateNoiseFloor(rms);
      _pushHistory(0);
    }
  }

  void _activate() {
    _active = true;
    _speechRun = 0;
    _silenceRun = 0;
    _lastSpeechFrame = _frameCount;
    _newSpeechFrames++;
    _pushHistory(1);
  }

  // Uma calibração inicial errada não pode manter o VAD ativo para sempre.
  // Só eleva o piso com evidência persistente de energia relativamente
  // estável; picos e voz modulada não são usados como ruído de fundo.
  void _observeAmbient(double rms) {
    if (rms < .0002) {
      if (_ambientWindow.isNotEmpty) _ambientWindow.clear();
      return;
    }
    _ambientWindow.add(rms);
    if (_ambientWindow.length > 75) _ambientWindow.removeAt(0);
    if (_ambientWindow.length < 60 || _frameCount % 5 != 0) return;
    final sorted = List<double>.of(_ambientWindow)..sort();
    final low = sorted[(sorted.length * .20).floor()];
    final middle = sorted[(sorted.length * .50).floor()];
    final high = sorted[(sorted.length * .80).floor()];
    if (middle > low * 1.55 || high > low * 2.1) return;
    // Um ruído estável mas oscilante pode ultrapassar continuamente o
    // limiar de saída calculado só pelo percentil baixo. Use o percentil
    // alto APENAS na janela de baixa variação e nível ambiente moderado.
    final stableNoise = high <= low * 1.5 && high <= .025;
    final estimate = (stableNoise ? high : low).clamp(.0001, .035).toDouble();
    // A tolerância de convergência deve ser menor que a histerese
    // de saída (1.12). Com 1.15 o piso estabiliza abaixo do ruído
    // e a fala permanece ativa mesmo em um ambiente constante.
    if (estimate > _noiseFloor * 1.03) {
      _noiseFloor = (_noiseFloor * .65 + estimate * .35).clamp(.0001, .035).toDouble();
      if (!_calibrated) {
        _calibrated = true;
        _calibration.clear();
      }
    }
  }

  void _updateNoiseFloor(double rms) {
    if (rms < .0002 && _noiseFloor > .001) return;
    _noiseFloor =
        (_noiseFloor * .94 + rms * .06).clamp(.0001, .035).toDouble();
  }

  void _pushHistory(int flag) {
    _speechFrames -= _history[_historyCursor];
    _history[_historyCursor] = flag;
    _speechFrames += flag;
    _historyCursor = (_historyCursor + 1) % historyFrames;
  }

  double _percentile(List<double> values, double percentile) {
    final sorted = List<double>.of(values)..sort();
    final index = ((sorted.length - 1) * percentile).floor();
    return sorted[index];
  }

  void markDecoded() => _newSpeechFrames = 0;

  void reset() {
    _history.fillRange(0, _history.length, 0);
    _calibration.clear();
    _ambientWindow.clear();
    _historyCursor = 0;
    _speechFrames = 0;
    _newSpeechFrames = 0;
    _frameCount = 0;
    _lastSpeechFrame = -100000;
    _frameSamples = 0;
    _squareSum = 0;
    _noiseFloor = .0012;
    _lastRms = 0;
    _calibrated = false;
    _active = false;
    _speechRun = 0;
    _earlySpeechRun = 0;
    _silenceRun = 0;
  }
}
