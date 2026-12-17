import 'dart:async';
import 'dart:developer' show Timeline;
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/asr_word_timing.dart';
import '../core/script_matcher.dart';
import '../core/reading_navigation.dart';
import '../core/app_colors.dart';
import '../widgets/flow_reader_text.dart';
import '../core/confirmed_word_cursor.dart';
import '../core/screen_awake_policy.dart';
import '../core/voice_scroll_gate.dart';
import '../core/voice_scroll_motion.dart';
import '../core/contextual_script_tracker.dart';
import '../services/remote_session.dart';
import '../services/shared_audio_capture.dart';
import '../services/voice_trace.dart';
import '../services/video_audio_composer.dart';
import '../services/script_repository.dart';
import '../services/reading_session_store.dart';
import '../services/android_permissions.dart';
import '../services/speech_follow_service.dart';
import 'remote_controller_page.dart';

enum PrompterMode { external, camera }
enum ScrollMode { speed, voice }

class TeleprompterPage extends StatefulWidget {
  const TeleprompterPage({super.key, this.startupBuilder});
  final Widget Function(String status, VoidCallback? skip)? startupBuilder;

  @override
  State<TeleprompterPage> createState() => _TeleprompterPageState();
}

class _TeleprompterPageState extends State<TeleprompterPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final _repository = ScriptRepository();
  final _sessionStore = ReadingSessionStore();
  Timer? _checkpointTimer;
  bool _checkpointWarning = false;
  bool _permissionSetupRunning = false;
  bool _restoring = true;
  late bool _opening;
  Timer? _startupLimit;
  bool _preparingAtLaunch = false;

  void _finishOpening() {
    if (!mounted || !_opening || !_scriptLoaded) return;
    _startupLimit?.cancel();
    setState(() => _opening = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _foreground) unawaited(_setupInitialPermissions());
    });
  }

  Future<void> _prepareAtLaunch() async {
    _preparingAtLaunch = true;
    _voiceStatus = 'Preparando reconhecimento de voz…';
    final clock = Stopwatch()..start();
    try {
      await _capture.prepareVoice();
    } catch (_) {
      // O Play ainda pode tentar a inicialização normal.
    } finally {
      if (mounted) {
        setState(() {
          _preparingAtLaunch = false;
          if (!_capture.voicePrepared && !_capture.running && !_playPending &&
              _scrollMode == ScrollMode.voice && _foreground) {
            _voiceStatus = 'Voz não preparada. Toque em Iniciar para tentar novamente.';
          }
        });
        voiceTrace.add('startup_voice_result', {
          'ready': _capture.voicePrepared, 'elapsed_ms': clock.elapsedMilliseconds,
        });
        _broadcast();
        _finishOpening();
      }
    }
  }
  bool _resumeCameraPreview = false;
  Future<void>? _backgroundPause;

  Map<String, Object?> _sessionData() => {
    'script': _script.text, 'active': _activeIndex, 'focus': _focusIndex,
    'highlight': _highlightIndex, 'font': _fontSize, 'speed': _speed,
    'mode': _mode.name, 'scrollMode': _scrollMode.name, 'mirror': _mirror,
    'editing': _editing, 'fullScreen': _fullScreen,
    'offset': _scroll.hasClients ? _scroll.offset : 0.0,
  };

  Future<void> _saveCheckpoint({bool force = false}) async {
    if (_restoring || !_scriptLoaded) return;
    try {
      await Future.wait<void>([
        _sessionStore.save(_sessionData()),
        voiceTrace.checkpoint(force: force),
      ]);
    } catch (e) {
      if (!_checkpointWarning && mounted) {
        _checkpointWarning = true;
        _notice('Falha ao salvar checkpoint local: $e');
      }
    }
  }

  Future<void> _setupInitialPermissions() async {
    if (!mounted || !_foreground || _permissionSetupRunning) return;
    _permissionSetupRunning = true;
    try {
      final status = await AndroidPermissions.status();
      if (!mounted || !_foreground || status == null || status['initialHandled'] == true) return;
      if (status['microphone'] == true && status['camera'] == true) {
        await AndroidPermissions.initialRequest(request: false);
        return;
      }
      final accepted = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Configurar câmera e microfone'),
          content: const Text('O microfone acompanha a leitura por voz; a câmera permite gravar vídeos. Autorize agora para não interromper sua leitura. Nenhum dos dois será ligado por esta configuração. Você pode usar o modo de velocidade sem conceder acesso.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Agora não')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Configurar permissões')),
          ],
        ),
      );
      if (mounted && _foreground) {
        await AndroidPermissions.initialRequest(request: accepted == true);
      }
    } catch (e) {
      if (mounted) _notice('Permissões podem ser concedidas ao usar cada recurso.');
    } finally { _permissionSetupRunning = false; }
  }

  void _restoreSession(Map<String, dynamic> state) {
    final last = _matcher.words.length - 1;
    int index(String key, int fallback) =>
        (state[key] is int ? state[key] as int : fallback).clamp(-1, last).toInt();
    double number(String key, double fallback, double min, double max) {
      final value = state[key];
      return value is num && value.isFinite ? value.toDouble().clamp(min, max).toDouble() : fallback;
    }
    _fontSize = number('font', _fontSize, 12, 200);
    _speed = number('speed', _speed, 10, 140);
    _scrollMode = state['scrollMode'] == 'speed' ? ScrollMode.speed : ScrollMode.voice;
    _mode = state['mode'] == 'camera' ? PrompterMode.camera : PrompterMode.external;
    _mirror = state['mirror'] == true;
    _editing = state['editing'] != false;
    _fullScreen = state['fullScreen'] == true;
    if (_fullScreen) _editing = false;
    _fullScreenControlsVisible = _fullScreen;
    _activeIndex = index('active', -1);
    _highlightIndex = index('highlight', -1);
    _focusIndex = index('focus', 0);
    // A nova captura começa no ponto visual já lido; não reprocessa
    // hipóteses de uma sessão anterior. A reprodução sempre fica pausada.
    if (_scrollMode == ScrollMode.voice && _highlightIndex > _activeIndex) {
      _activeIndex = _highlightIndex;
    }
    _tracker = ContextualScriptTracker(_script.text, anchor: _activeIndex, highlight: _highlightIndex);
    _readingCursor.seek(_activeIndex);
    if (_mode == PrompterMode.camera) _cameraError = 'Toque para reativar a câmera';
    final offset = number('offset', 0, 0, 10000000);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_fullScreen) {
        unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky).catchError((Object _) {}));
      }
      if (_scroll.hasClients) {
        _scroll.jumpTo(offset.clamp(0.0, _scroll.position.maxScrollExtent).toDouble());
      }
      _syncScreenAwake();
    });
  }
  final _script = TextEditingController(text: ScriptRepository.sample);
  final _scroll = ScrollController();
  late final SpeechFollowService _speech = SpeechFollowService(
    onTranscript: _onTranscript,
    onStatus: (status) {
      if (mounted) setState(() => _voiceStatus = status);
    },
    onError: (message) {
      if (mounted) setState(() => _voiceStatus = message);
    },
    onUnavailable: () {
      _nativeUnavailableThisSession = true;
      if (mounted && _playing && !_playPending &&
          _mode == PrompterMode.external && _scrollMode == ScrollMode.voice) {
        unawaited(_recoverLocalVoice());
      }
    },
  );
  late final SharedAudioCapture _capture = SharedAudioCapture(
    onTranscript: _onTranscript,
    onTimedTranscript: _onTimedTranscript,
    onSpeechActivity: _onSpeechActivity,
    onStatus: (status) {
      if (mounted) setState(() => _voiceStatus = status);
    },
  );
  ScriptMatcher _matcher = ScriptMatcher(ScriptRepository.sample);
  late ContextualScriptTracker _tracker = ContextualScriptTracker(_script.text);
  late ConfirmedWordCursor _readingCursor = ConfirmedWordCursor(
    wordCount: _matcher.words.length,
  );
  RemoteHost? _host;
  CameraController? _camera;
  List<CameraDescription> _cameras = [];
  Timer? _ticker;
  Timer? _saveTimer;
  Future<void> _scriptSaveQueue = Future<void>.value();
  String _lastScriptText = ScriptRepository.sample;
  int _scriptRevision = 0;
  bool _scriptLoaded = false;
  bool _remoteSavingScript = false;
  List<List<int>>? _cachedWordOffsets;
  int _lastDiagnosticAt = 0;
  double? _voiceDestination;
  late final Ticker _voiceMotionTicker;
  Duration? _voiceMotionLastFrame;
  int _voiceMotionEpoch = 0;
  int _scrollRequest = 0;
  Timer? _fullScreenControlsTimer;
  Future<void> _wakeLockSequence = Future<void>.value();
  bool _foreground = true;
  bool? _wakeLockRequested;

  PrompterMode _mode = PrompterMode.external;
  ScrollMode _scrollMode = ScrollMode.voice;
  bool _switchingVoiceEngine = false;
  bool _nativeUnavailableThisSession = false;
  bool _editing = true;
  bool _fullScreen = false;
  bool _fullScreenControlsVisible = false;
  bool _playing = false;
  bool _mirror = false;
  bool _recording = false;
  bool _cameraBusy = false;
  bool _recordingBusy = false;
  bool _playPending = false;
  int _playGeneration = 0;
  bool _remoteConnected = false;
  bool _allowRemoteRecording = false;
  double _fontSize = 36;
  bool _manualScrolling = false;
  bool _resettingVoice = false;
  int _seekGeneration = 0;
  int? _undoIndex;
  int _lastSpeedBroadcast = 0;
  final _readerKey = GlobalKey();
  late ReadingNavigation _navigation = ReadingNavigation(_script.text, _matcher.words);
  Future<void> _fontSaveQueue = Future<void>.value();
  double _speed = 40;
  double _viewerWidth = 320;
  double _viewerHeight = 400;
  int _activeIndex = -1; // última palavra CONFIRMADA pelo reconhecimento
  int _focusIndex = 0; // próxima palavra a ler, sem previsão temporal
  final ValueNotifier<int> _highlight = ValueNotifier<int>(-1);
  int get _highlightIndex => _highlight.value;
  set _highlightIndex(int value) => _highlight.value = value;
  final VoiceScrollGate _voiceScrollGate = VoiceScrollGate();
  bool _voiceIsSpeaking = false;
  int _voiceScrollEpoch = 0;
  bool _pendingVoiceActivity = false;
  String _voiceStatus = 'Inativo';
  String _lastRecognizedText = '';
  List<AsrWordTiming>? _currentTimedWords;
  double _currentAudioEndMs = 0;
  String _firstRawHypothesis = '';
  String _firstMatchedWord = '';
  String _firstHighlightedWord = '';
  final Stopwatch _voiceSessionClock = Stopwatch();
  int? _firstRawMs;
  int? _firstMatchMs;
  int? _firstHighlightMs;
  int? _firstVoiceMs;
  String? _cameraError;
  String? _latestVideo;
  String? _latestAudio;
  int _recordStartSample = 0;

  @override
  void initState() {
    super.initState();
    _voiceMotionTicker = createTicker(_stepVoiceMotion);
    WidgetsBinding.instance.addObserver(this);
    _script.addListener(_scriptChanged);
    _opening = widget.startupBuilder != null;
    _load();
  }

  Future<void> _load() async {
    try {
      final savedSession = await _sessionStore.load();
      if (!mounted) return;
      // Reutiliza o mesmo cache do Play. Não cria um segundo motor na abertura.
      if (_foreground && savedSession?['scrollMode'] != 'speed') {
        unawaited(_prepareAtLaunch());
      }
      var recoveredDiagnostic = false;
      try { recoveredDiagnostic = await voiceTrace.restore(); }
      catch (e) { if (mounted) _notice('Não foi possível recuperar o diagnóstico: $e'); }
      final content = savedSession?['script'] as String? ?? await _repository.load();
      final savedVideos = await _repository.listVideos();
      final savedFont = await _repository.loadFontSize();
      if (mounted) {
        _script.text = content;
        setState(() {
          _fontSize = savedFont;
          _matcher = ScriptMatcher(content);
          _navigation = ReadingNavigation(content, _matcher.words);
          _tracker = ContextualScriptTracker(_script.text);
          _readingCursor = ConfirmedWordCursor(
            wordCount: _matcher.words.length,
          );
          _activeIndex = -1;
          _highlightIndex = -1;
          _focusIndex = _readingCursor.nextIndex;
          if (savedVideos.isNotEmpty) _latestVideo = savedVideos.first;
          if (savedSession != null) _restoreSession(savedSession);
        });
        if ((recoveredDiagnostic && voiceTrace.enabled) || (savedSession != null && _highlightIndex >= 0)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _notice('Sessão recuperada. Pressione Play para continuar.');
          });
        }
      }
    } catch (e) {
      if (mounted) _notice('Não foi possível abrir o roteiro salvo: $e');
    } finally {
      if (mounted) {
        setState(() { _scriptLoaded = true; _restoring = false; });
        _checkpointTimer = Timer.periodic(const Duration(seconds: 2), (_) {
          unawaited(_saveCheckpoint());
        });
        _broadcast();
        if (!_opening) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(_setupInitialPermissions());
          });
        } else if (!_preparingAtLaunch || _scrollMode == ScrollMode.speed) {
          _finishOpening();
        } else {
          _startupLimit = Timer(const Duration(seconds: 25), _finishOpening);
        }
      }
    }
  }

  Future<void> _persistScript(String text) {
    final next = _scriptSaveQueue.catchError((Object _) {}).then((_) => _repository.save(text));
    _scriptSaveQueue = next;
    return next;
  }

  bool get _canSaveRemoteScript => mounted && _scriptLoaded && !_playing &&
      !_playPending && !_recording && !_recordingBusy && !_remoteSavingScript;

  Future<void> _saveRemoteScript(dynamic value) async {
    if (!_canSaveRemoteScript) {
      throw StateError('Pause a leitura e finalize a gravação antes de salvar o roteiro.');
    }
    if (value is! Map<String, dynamic> || value['text'] is! String ||
        value['revision'] is! int) {
      throw StateError('Roteiro ou revisão inválidos.');
    }
    final text = value['text'] as String;
    final revision = value['revision'] as int;
    if (text.trim().isEmpty || text.length > 100000) {
      throw StateError('O roteiro deve ter entre 1 e 100.000 caracteres.');
    }
    if (revision != _scriptRevision) {
      throw StateError('O roteiro foi alterado no aparelho. Recarregue o texto antes de salvar.');
    }
    _saveTimer?.cancel();
    setState(() => _remoteSavingScript = true);
    _broadcast();
    try {
      await _persistScript(text);
      if (!mounted) return;
      if (revision != _scriptRevision) {
        await _persistScript(_script.text);
        throw StateError('O roteiro foi alterado durante o salvamento. Recarregue o texto.');
      }
      if (text != _script.text) {
        _script.text = text;
        if (_scroll.hasClients) _scroll.jumpTo(0);
        _scrollToFocus(force: true);
      }
    } finally {
      if (mounted) {
        setState(() => _remoteSavingScript = false);
        _broadcast();
      }
    }
  }

  void _scriptChanged() {
    if (_script.text == _lastScriptText) return;
    _lastScriptText = _script.text;
    _scriptRevision++;
    _cachedWordOffsets = null;
    _voiceScrollEpoch++;
    _stopVoiceMotion();
    _undoIndex = null;
    _matcher = ScriptMatcher(_script.text);
    _navigation = ReadingNavigation(_script.text, _matcher.words);
    _tracker = ContextualScriptTracker(_script.text);
    _readingCursor = ConfirmedWordCursor(
      wordCount: _matcher.words.length,
    );
    _focusIndex = _readingCursor.nextIndex;
    _highlightIndex = -1;
    _voiceIsSpeaking = false;
    _voiceScrollGate.reset();
    _activeIndex = -1;
    _lastRecognizedText = '';
    _broadcast();
    _saveTimer?.cancel();
    if (_remoteSavingScript || _restoring) return;
    _saveTimer = Timer(const Duration(milliseconds: 600), () async {
      try {
        await _persistScript(_script.text);
      } catch (e) {
        if (mounted) _notice('Falha ao salvar roteiro: $e');
      }
    });
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
    );
  }

  void _broadcast() => _host?.sendState();

  /// Mantém o display ligado durante leitura, tela cheia, preparação ou
  /// gravação. Solicitações são serializadas para uma desativação não ser
  /// sobrescrita por uma ativação assíncrona que terminou depois.
  void _syncScreenAwake() {
    final enable = (_foreground && _remoteConnected) || ScreenAwakePolicy.shouldKeepAwake(
      foreground: _foreground,
      fullScreen: _fullScreen,
      playing: _playing,
      recording: _recording,
      preparing: _playPending || _recordingBusy,
    );
    if (_wakeLockRequested == enable) return;
    _wakeLockRequested = enable;
    _wakeLockSequence = _wakeLockSequence
        .catchError((Object _) {})
        .then((_) => enable ? WakelockPlus.enable() : WakelockPlus.disable())
        .catchError((Object error) {
          if (_wakeLockRequested == enable) _wakeLockRequested = null;
          if (mounted) _notice('Não foi possível controlar a tela ativa: $error');
        });
  }

  /// A tela de leitura ocupa o display do aplicativo. A ocultação das barras
  /// do sistema é best-effort: Android com target API 36+ exige edge-to-edge.
  void _enterFullScreen({bool showControls = false}) {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _fullScreenControlsTimer?.cancel();
    setState(() {
      _editing = false;
      _fullScreen = true;
      // No modo de prévia, mantenha os controles visíveis para iniciar a leitura.
      // Durante a leitura, o roteiro ocupa toda a área sem controles sobrepostos.
      _fullScreenControlsVisible = showControls;
    });
    _syncScreenAwake();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky)
        .catchError((Object _) {}));
    if (showControls && _playing) _autoHideFullScreenControls();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _fullScreen) _scrollToFocus(force: true);
    });
  }

  void _exitFullScreen() {
    _fullScreenControlsTimer?.cancel();
    if (mounted) {
      setState(() {
        _fullScreen = false;
        _fullScreenControlsVisible = false;
      });
    }
    _syncScreenAwake();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge)
        .catchError((Object _) {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollToFocus(force: true);
    });
  }

  void _toggleFullScreenControls() {
    if (!_fullScreen || !mounted) return;
    _fullScreenControlsTimer?.cancel();
    final visible = !_fullScreenControlsVisible;
    setState(() => _fullScreenControlsVisible = visible);
    if (visible && _playing) _autoHideFullScreenControls();
  }

  void _autoHideFullScreenControls() {
    _fullScreenControlsTimer?.cancel();
    _fullScreenControlsTimer = Timer(const Duration(seconds: 6), () {
      if (mounted && _fullScreen && _playing) {
        setState(() => _fullScreenControlsVisible = false);
      }
    });
  }

  Future<void> _togglePlayback() async {
    if (_playing) {
      await _pause();
    } else {
      try {
        await _play();
      } catch (_) {
        // Mensagem detalhada já exibida no próprio aplicativo.
      }
    }
  }

  Future<void> _toggleRecording() async {
    if (_recordingBusy) return;
    try {
      if (_recording) {
        await _stopRecording();
      } else {
        await _startRecording();
      }
    } catch (_) {
      // Mensagem detalhada já exibida no próprio aplicativo.
    }
  }

  Map<String, dynamic> _snapshot() => {
        'playing': _playing,
        'script': _script.text,
        'wordOffsets': _cachedWordOffsets ??= [for (final word in _matcher.words) [word.start, word.end]],
        'scriptRevision': _scriptRevision,
        'scriptEditable': _canSaveRemoteScript,
        'highlightIndex': _highlightIndex,
        'allowRemoteRecording': _allowRemoteRecording,
        'undoAvailable': _undoIndex != null,
        'viewportWidth': _viewerWidth,
        'viewportHeight': _viewerHeight,
        'mode': _mode == PrompterMode.camera ? 'camera' : 'external',
        'scrollMode': _scrollMode.name,
        'mirror': _mirror,
        'speed': _speed,
        'fontSize': _fontSize,
        'activeIndex': _activeIndex,
        'readingIndex': _focusIndex,
        'anticipationWords': 0, // sem previsão: avança só na palavra confirmada
        'recording': _recording,
        'voicePreparing': _preparingAtLaunch,
        'voicePrepared': _capture.voicePrepared,
        'voiceListening': _capture.followingVoice || _speech.running,
      };

  void _onTimedTranscript(
    String transcript,
    bool isFinal,
    List<AsrWordTiming> words,
    double audioEndMs,
  ) {
    _currentTimedWords = words;
    _currentAudioEndMs = audioEndMs;
    try {
      _onTranscript(transcript, isFinal);
    } finally {
      _currentTimedWords = null;
    }
  }

  void _onTranscript(String transcript, bool isFinal) {
    if (voiceTrace.enabled) voiceTrace.add('transcript_callback', {'text': transcript, 'final': isFinal, 'playing': _playing, 'pending': _playPending, 'manual': _manualScrolling, 'resetting': _resettingVoice, 'mode': _scrollMode.name});
    if (!_foreground || (!_playing && !_playPending) || _scrollMode != ScrollMode.voice || !mounted ||
        _manualScrolling || _resettingVoice) return;
    final heard = transcript.trim();
    if (heard.isEmpty) return;

    // Registra a hipótese bruta ANTES do gate: permite distinguir atraso do
    // motor de um erro de alinhamento sem armazenar áudio ou enviar dados.
    if (_firstRawHypothesis.isEmpty) {
      _firstRawHypothesis = heard.length > 100 ? heard.substring(0, 100) : heard;
      _firstRawMs = _voiceSessionClock.elapsedMilliseconds;
      voiceTrace.add('first_hypothesis_received', {
        'session_ms': _firstRawMs,
        'after_speech_ms': _firstVoiceMs == null ? null : _firstRawMs! - _firstVoiceMs!,
        'audio_end_ms': _currentAudioEndMs, 'text': _firstRawHypothesis, 'final': isFinal,
      });
    }
    final streaming = _capture.streamingVoice;
    final initialEvidence = streaming &&
        _capture.streamingHasRecentSpeechEvidence && !_voiceScrollGate.isSpeaking;
    final allowFirstLateHighlight = streaming && _firstMatchedWord.isEmpty;
    final decision = _voiceScrollGate.decide(
      hasActivityDetector: !_speech.running,
      initialSpeechEvidence: initialEvidence,
      allowFirstLateHighlight: allowFirstLateHighlight,
      isFinal: streaming && isFinal,
    );
    if (voiceTrace.enabled) voiceTrace.add('gate', {'decision': decision.name, 'speaking': _voiceScrollGate.isSpeaking, 'recent_pcm': initialEvidence, 'confirmed': _activeIndex, 'focus': _focusIndex, 'highlight': _highlightIndex});
    if (decision == VoiceScrollDecision.ignore) {
      if (isFinal && streaming) {
        _tracker = ContextualScriptTracker(_script.text,
          anchor: _highlightIndex >= 0 ? _highlightIndex : _activeIndex,
          highlight: _highlightIndex);
        _activeIndex = _tracker.state.confirmed;
        _readingCursor.seek(_activeIndex);
      }
      // O painel diagnóstico deve continuar mostrando o que o ASR ouviu.
      if (_lastRecognizedText != heard) {
        final diagnostic = heard.length > 100 ? heard.substring(heard.length - 100) : heard;
        if (!_fullScreen || _fullScreenControlsVisible) {
          setState(() => _lastRecognizedText = diagnostic);
        } else {
          _lastRecognizedText = diagnostic;
        }
      }
      return;
    }

    final alignmentStart = Timeline.now;
    final previousHighlight = _highlightIndex;
    final timedWords = _currentTimedWords;
    // A primeira hipótese pode chegar depois do VAD já ter parado. Nesse caso
    // aceitamos uma âncora contextual, mas continuamos sem rolar a tela.
    final adjacentOnly = decision == VoiceScrollDecision.highlightOnly && !allowFirstLateHighlight;
    final timedUpdate = timedWords == null ? null : _tracker.acceptTimedWords(
      timedWords, isFinal: isFinal, adjacentOnly: adjacentOnly, allowRewind: false,
    );
    final timedMatches = timedUpdate?.matches ?? const <TimedScriptWordMatch>[];
    final fullUpdate = timedUpdate?.state ?? _tracker.accept(heard, isFinal: isFinal,
      adjacentOnly: adjacentOnly, allowRewind: false);
    // A hipótese já foi reconhecida: mostre a última palavra imediatamente.
    // Não reproduza palavras antigas em frames artificiais; a rolagem é
    // interpolada independentemente e nunca alimenta o cursor de leitura.
    final update = fullUpdate;
    if (streaming && isFinal) _voiceScrollGate.onFinal(decision);
    if (voiceTrace.enabled && timedMatches.isNotEmpty) {
      voiceTrace.add('timed_script_matches', {
        'indices': timedMatches.map((match) => match.index).toList(),
        'audio_end_ms': _currentAudioEndMs,
        'recognized_words': timedWords?.length ?? 0,
      });
    }
    final changed = update.highlight != _highlightIndex;
    final firstMatchIndex = timedMatches.isNotEmpty ? timedMatches.first.index
        : (fullUpdate.highlight != previousHighlight ? fullUpdate.highlight : -1);
    if (_firstMatchedWord.isEmpty && firstMatchIndex >= 0 && firstMatchIndex < _matcher.words.length) {
      _firstMatchedWord = _matcher.words[firstMatchIndex].text;
      _firstMatchMs = _voiceSessionClock.elapsedMilliseconds;
      voiceTrace.add('first_script_match', {
        'session_ms': _firstMatchMs,
        'after_speech_ms': _firstVoiceMs == null ? null : _firstMatchMs! - _firstVoiceMs!,
        'index': firstMatchIndex, 'word': _firstMatchedWord,
        'audio_end_ms': _currentAudioEndMs, 'timed': timedWords != null,
      });
    }
    if (voiceTrace.enabled) voiceTrace.add('alignment', {
      'duration_us': Timeline.now - alignmentStart,
      'confirmed': update.confirmed, 'display': update.display,
      'cursor_gap': update.display - update.confirmed, 'final': isFinal,
      'highlight': update.highlight, 'changed': changed,
      'timed_words': timedWords?.length ?? 0,
      'timed_matches': timedUpdate?.matches.length ?? 0,
      'timed_revision': timedUpdate?.revised ?? false,
      'audio_end_ms': _currentAudioEndMs,
      'word': update.highlight >= 0 && update.highlight < _matcher.words.length ? _matcher.words[update.highlight].text : null,
    });
    if (update.confirmed != _readingCursor.confirmedIndex) {
      _readingCursor.seek(update.confirmed);
    }
    _activeIndex = update.confirmed;
    // O diagnóstico não precisa repintar o leitor a cada parcial repetida.
    // O cursor visual, por outro lado, é atualizado imediatamente quando muda.
    final diagnostic = heard.length > 100
        ? heard.substring(heard.length - 100) : heard;
    final now = DateTime.now().millisecondsSinceEpoch;
    final showDiagnostic = !_fullScreen || _fullScreenControlsVisible;
    final refreshDiagnostic = showDiagnostic &&
        diagnostic != _lastRecognizedText && now - _lastDiagnosticAt >= 200;
    if (!showDiagnostic) _lastRecognizedText = diagnostic;
    if (changed) {
      if (update.display < _focusIndex - 1) {
        _undoIndex = _focusIndex;
        _voiceScrollEpoch++;
      }
      _focusIndex = (update.display + 1).clamp(0, _matcher.words.length - 1).toInt();
      _highlightIndex = update.highlight;
      if (voiceTrace.enabled) voiceTrace.add('highlight_requested', {'index': update.highlight});
      if (_firstHighlightMs == null && update.highlight >= 0) {
        _firstHighlightMs = _voiceSessionClock.elapsedMilliseconds;
        _firstHighlightedWord = _matcher.words[update.highlight].text;
        voiceTrace.add('first_highlight', {
          'session_ms': _firstHighlightMs,
          'after_speech_ms': _firstVoiceMs == null ? null : _firstHighlightMs! - _firstVoiceMs!,
          'index': update.highlight, 'word': _firstHighlightedWord,
        });
      }
    }
    // O cursor já solicitou repaint diretamente; não reconstrua a câmera
    // e o roteiro inteiro a cada palavra. Controles visíveis são atualizados
    // separadamente para manter os indicadores e diagnóstico.
    if (showDiagnostic && (refreshDiagnostic || changed)) {
      setState(() {
        if (refreshDiagnostic) {
          _lastDiagnosticAt = now;
          _lastRecognizedText = diagnostic;
        }
      });
    }

    if (changed) {
      _voiceScrollGate.onConfirmed(decision);
      if (_playing && decision == VoiceScrollDecision.advance) {
        _scrollToFocus();
      }
      // Uma única correção tardia atualiza o destaque da palavra efetivamente
      // lida, mas NÃO altera a posição visual durante a pausa.
      _broadcast();
    }
  }

  void _onSpeechActivity(bool active) {
    if (!mounted || _scrollMode != ScrollMode.voice) return;
    if (!_playing && !_playPending) return;
    if (active && _firstVoiceMs == null) {
      _firstVoiceMs = _voiceSessionClock.elapsedMilliseconds;
      voiceTrace.add('first_speech_detected', {'session_ms': _firstVoiceMs});
    }
    voiceTrace.add('speech_activity', {'speaking': active});
    _voiceScrollGate.onSpeechActivity(active);
    if (!_playing) {
      _pendingVoiceActivity = active;
      return;
    }
    if (!active) {
      // Invalida callbacks de layout agendados antes do silêncio e cancela
      // a animação em andamento, para que nenhum frame posterior avance.
      if (!_manualScrolling) {
        _voiceScrollEpoch++;
        _freezeAutomaticScroll();
      }
    }
    if (_voiceIsSpeaking != active) {
      _voiceIsSpeaking = active;
      if (!_fullScreen || _fullScreenControlsVisible) setState(() {});
    }
    if (active && _highlightIndex >= 0) _scrollToFocus();
  }

  void _stopVoiceMotion() {
    _scrollRequest++;
    _voiceDestination = null;
    _voiceMotionLastFrame = null;
    _voiceMotionTicker.stop();
  }

  void _freezeAutomaticScroll() {
    _stopVoiceMotion();
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.offset);
  }

  void _stepVoiceMotion(Duration elapsed) {
    if (!mounted || !_scroll.hasClients || !_playing || !_foreground ||
        _manualScrolling || _scrollMode != ScrollMode.voice ||
        _voiceMotionEpoch != _voiceScrollEpoch ||
        (!_speech.running && !_voiceScrollGate.isSpeaking) ||
        _voiceDestination == null) {
      _stopVoiceMotion();
      return;
    }
    final previous = _voiceMotionLastFrame;
    _voiceMotionLastFrame = elapsed;
    final seconds = previous == null
        ? 1 / 60 : (elapsed - previous).inMicroseconds / 1000000;
    final target = _voiceDestination!.clamp(0.0, _scroll.position.maxScrollExtent).toDouble();
    final current = _scroll.offset;
    final next = VoiceScrollMotion.step(
      current: current, target: target, seconds: seconds, viewport: _viewerHeight,
    );
    if ((next - current).abs() > .001) _scroll.jumpTo(next);
    if ((next - target).abs() < .001) {
      _voiceMotionTicker.stop();
      _voiceMotionLastFrame = null;
      if (voiceTrace.enabled) voiceTrace.add('voice_scroll_settled', {'offset': next});
    }
  }

  TextStyle _readingStyle() => TextStyle(
        fontSize: _fontSize,
        color: Colors.white,
        height: 1.5,
        fontWeight: FontWeight.w600,
      );

  void _scrollToFocus({bool force = false}) {
    // No modo Voz, o detector de silêncio bloqueia qualquer reposicionamento
    // espontâneo, mesmo se já houver uma animação agendada para este frame.
    bool blockedBySilence() => !force && _playing &&
        _scrollMode == ScrollMode.voice && !_speech.running &&
        !_voiceScrollGate.isSpeaking;
    if (_manualScrolling || blockedBySilence()) return;
    final capturedEpoch = _voiceScrollEpoch;
    final request = ++_scrollRequest;
    // Fixar a última palavra lida no terço superior, mantendo as próximas
    // linhas visíveis. Sem confirmação do ASR não há chamada automática.
    final targetIndex = _scrollMode == ScrollMode.voice
        ? (force || _highlightIndex < 0 ? _focusIndex : _highlightIndex)
        : (_activeIndex >= 0 ? _activeIndex : _focusIndex);
    if (targetIndex < 0 || targetIndex >= _matcher.words.length) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _manualScrolling || blockedBySilence() ||
          capturedEpoch != _voiceScrollEpoch || request != _scrollRequest) return;
      if (targetIndex >= _matcher.words.length) return;
      final word = _matcher.words[targetIndex];
      final render = _readerKey.currentContext?.findRenderObject();
      if (render is! FlowReaderRender || !render.hasSize || targetIndex >= _matcher.words.length) return;
      final boxes = render.getBoxesForSelection(TextSelection(baseOffset: word.start, extentOffset: word.end));
      if (boxes.isEmpty) return;
      final destination = (boxes.first.top - _viewerHeight * .075)
          .clamp(0.0, _scroll.position.maxScrollExtent).toDouble();
      // Palavras da mesma linha compartilham a posição vertical. Não reinicie
      // a animação se a linha de destino não mudou.
      if (!force && _scrollMode == ScrollMode.voice &&
          _voiceDestination != null && (_voiceDestination! - destination).abs() < 1.5) return;
      if (!force && _playing && _scrollMode == ScrollMode.voice) {
        _voiceDestination = destination;
        _voiceMotionEpoch = capturedEpoch;
        if (voiceTrace.enabled) voiceTrace.add('voice_scroll_target', {
          'index': targetIndex, 'from': _scroll.offset, 'to': destination,
        });
        if (!_voiceMotionTicker.isActive && (_scroll.offset - destination).abs() > .5) {
          _voiceMotionLastFrame = null;
          _voiceMotionTicker.start();
        }
      } else {
        _voiceMotionTicker.stop();
        _voiceMotionLastFrame = null;
        _voiceDestination = null;
        if ((_scroll.offset - destination).abs() < 1.5) return;
        _scroll.animateTo(destination, duration: const Duration(milliseconds: 180), curve: Curves.easeOutCubic);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _tick(Timer _) {
    if (!_playing || !_scroll.hasClients || _manualScrolling || _scrollMode == ScrollMode.voice) {
      return; // o modo Voz NUNCA avança pelo relógio nem pelo VAD
    }
    final end = _scroll.position.maxScrollExtent;
    final next = math.min(end, _scroll.offset + _speed / 30);
    _scroll.jumpTo(next);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastSpeedBroadcast >= 250) {
      _lastSpeedBroadcast = now;
      _focusIndex = _wordAtReadingLine();
      _activeIndex = _focusIndex;
      _broadcast();
    }
    if (next >= end) _pause();
  }

  Future<bool> _nativeLocalVoiceAvailable() async => false; // serviço nativo falhou no teste de campo

  bool _sameVoiceSession(int generation) => mounted &&
      generation == _playGeneration && _mode == PrompterMode.external &&
      _scrollMode == ScrollMode.voice;

  Future<void> _startAutomaticExternalVoice(int generation) async {
    if (voiceTrace.enabled && voiceTrace.recordAudio) {
      voiceTrace.add('diagnostic_engine_forced', {'engine': 'Nemotron streaming', 'native_asr_bypassed': true});
      await _capture.start(followVoice: true, saveAudio: false);
      return;
    }
    if (await _nativeLocalVoiceAvailable() && _sameVoiceSession(generation)) {
      bool ready = false;
      try {
        ready = await _speech.start(onDevice: true);
      } catch (_) {
        // A liberação abaixo deve ocorrer antes da captura PCM.
      }
      if (ready && !_nativeUnavailableThisSession && _sameVoiceSession(generation)) {
        return;
      }
      await _speech.stop();
      if (!_sameVoiceSession(generation)) return;
      _tracker = ContextualScriptTracker(_script.text, anchor: _activeIndex, highlight: _highlightIndex);
    }
    if (!_sameVoiceSession(generation)) return;
    await _capture.start(followVoice: true, saveAudio: false);
    if (!_sameVoiceSession(generation)) await _capture.discard();
  }

  Future<void> _recoverLocalVoice() async {
    if (_switchingVoiceEngine || !_playing || _recording) return;
    _switchingVoiceEngine = true;
    final generation = _playGeneration;
    try {
      if (mounted) setState(() => _voiceStatus = 'Reconectando reconhecimento de voz...');
      await _speech.stop();
      if (!_sameVoiceSession(generation) || !_playing) return;
      _tracker = ContextualScriptTracker(_script.text, anchor: _activeIndex, highlight: _highlightIndex);
      _voiceScrollGate.reset();
      _voiceScrollEpoch++;
      _freezeAutomaticScroll();
      _voiceIsSpeaking = false;
      await _capture.start(followVoice: true, saveAudio: false);
      if (!_sameVoiceSession(generation) || !_playing) {
        await _capture.discard();
        return;
      }
      _broadcast();
    } catch (e) {
      if (_sameVoiceSession(generation) && _playing) {
        await _pause();
        if (mounted) _notice('Não foi possível recuperar o reconhecimento de voz: $e');
      }
    } finally {
      _switchingVoiceEngine = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _play() async {
    if (!_foreground || _restoring || _permissionSetupRunning || _backgroundPause != null) return;
    if (_remoteSavingScript) throw StateError('Aguarde o salvamento do roteiro.');
    if (_playing) {
      _enterFullScreen();
      return;
    }
    if (_playPending || _switchingVoiceEngine) return;
    // Entrar na tela cheia ANTES de carregar o Whisper (pode ser demorado).
    _enterFullScreen();
    _voiceScrollGate.reset();
    // Nova sessão de áudio: não confundir a primeira parcial com a fala antiga.
    _tracker = ContextualScriptTracker(_script.text, anchor: _activeIndex, highlight: _highlightIndex);
    _nativeUnavailableThisSession = false;
    _firstRawHypothesis = '';
    _firstMatchedWord = '';
    _firstHighlightedWord = '';
    _firstRawMs = null;
    _firstMatchMs = null;
    _firstHighlightMs = null;
    _firstVoiceMs = null;
    _voiceSessionClock..reset()..start();
    if (voiceTrace.enabled) voiceTrace.add('play', {'script': _script.text, 'focus': _focusIndex, 'anchor': _activeIndex, 'highlight': _highlightIndex, 'camera': _mode == PrompterMode.camera, 'font_size': _fontSize, 'voice_model_preloaded': _capture.voicePrepared});
    _playPending = true;
    _broadcast();
    _pendingVoiceActivity = false;
    if (mounted) setState(() {});
    final generation = ++_playGeneration;
    // Reprepare em paralelo à checagem de permissão após liberação por
    // memória, apenas quando o usuário solicitou Play em primeiro plano.
    if (_foreground && _scrollMode == ScrollMode.voice && !_capture.running && !_capture.voicePrepared) {
      unawaited(_capture.prepareVoice(explicitPlay: true));
    }
    try {
      if (_matcher.words.isEmpty) {
        throw StateError('Escreva um roteiro para começar.');
      }
      if (_scrollMode == ScrollMode.voice) {
        if (_mode == PrompterMode.camera) {
          // Mesmo fluxo PCM usado para salvar a voz da gravação.
          await _capture.start(followVoice: true);
        } else {
          // Um único motor por vez. O leitor externo tenta o serviço local
          // do Android; em caso de indisponibilidade usa o ASR embarcado.
          await _startAutomaticExternalVoice(generation);
        }
        if (generation != _playGeneration) {
          if (_capture.running && !_recording) await _capture.discard();
          if (_speech.running) await _speech.stop();
          return;
        }
      }
      if (mounted) {
        setState(() {
          _editing = false;
          _playing = true;
          if (_scrollMode == ScrollMode.voice) {
            _voiceIsSpeaking = _pendingVoiceActivity;
            _focusIndex = (_tracker.state.display + 1).clamp(0, _matcher.words.length - 1).toInt();
          }
        });
        _ticker?.cancel();
        if (_scrollMode == ScrollMode.speed) {
          _ticker = Timer.periodic(const Duration(milliseconds: 33), _tick);
        }
        if (_fullScreenControlsVisible) _autoHideFullScreenControls();
        if (_scrollMode == ScrollMode.voice && _voiceScrollGate.isSpeaking && _highlightIndex >= 0) {
          _scrollToFocus();
        }
      }
      _broadcast();
    } catch (e) {
      if (mounted) {
        setState(() => _fullScreenControlsVisible = true);
        _notice('Não foi possível iniciar a leitura: $e');
      }
      rethrow;
    } finally {
      _playPending = false;
      _syncScreenAwake();
      _broadcast();
      if (mounted) setState(() {});
      if (_nativeUnavailableThisSession && _sameVoiceSession(generation) &&
          _playing && !_capture.running && !_speech.running) {
        unawaited(_recoverLocalVoice());
      }
    }
  }

  Future<void> _pause() async {
    int? afterSpeech(int? value) => value == null || _firstVoiceMs == null ? null : value - _firstVoiceMs!;
    voiceTrace.add('voice_latency_summary', {
      'speech_onset_session_ms': _firstVoiceMs,
      'first_hypothesis_session_ms': _firstRawMs,
      'first_match_session_ms': _firstMatchMs,
      'first_highlight_session_ms': _firstHighlightMs,
      'hypothesis_after_speech_ms': afterSpeech(_firstRawMs),
      'match_after_speech_ms': afterSpeech(_firstMatchMs),
      'highlight_after_speech_ms': afterSpeech(_firstHighlightMs),
    });
    voiceTrace.add('pause', {'metrics': _capture.voiceMetrics});
    // Não solta o microfone enquanto a inicialização do vídeo está em curso.
    if (_recordingBusy && !_recording) return;
    ++_playGeneration;
    ++_seekGeneration;
    _resettingVoice = false;
    _manualScrolling = false;
    _ticker?.cancel();
    _pendingVoiceActivity = false;
    _voiceScrollGate.reset();
    _voiceScrollEpoch++;
    _freezeAutomaticScroll();
    _voiceIsSpeaking = false;
    if (_speech.running || _switchingVoiceEngine) await _speech.stop();
    // Ao pausar a leitura durante um vídeo, o microfone segue gravando.
    if (_recording && _capture.running) {
      _capture.pauseFollowing(); // O WAV continua, mesmo com o texto pausado.
    } else if (_capture.running) {
      await _capture.discard(keepPrepared: _foreground && _scrollMode == ScrollMode.voice);
    }
    if (mounted) {
      setState(() {
        _playing = false;
        if (_fullScreen) _fullScreenControlsVisible = true;
      });
    }
    _fullScreenControlsTimer?.cancel();
    _syncScreenAwake();
    _broadcast();
    await _saveCheckpoint(force: true);
  }

  Future<void> _restart() async {
    await _pause();
    _undoIndex = null;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _tracker = ContextualScriptTracker(_script.text);
    _readingCursor.seek(-1);
    if (mounted) {
      setState(() {
        _activeIndex = -1;
        _highlightIndex = -1;
        _focusIndex = _readingCursor.nextIndex;
      });
    }
    _broadcast();
  }

  int _wordAtReadingLine() {
    final render = _readerKey.currentContext?.findRenderObject();
    if (render is! FlowReaderRender || !render.hasSize || !_scroll.hasClients) return _focusIndex;
    final offset = render.getPositionForOffset(Offset(
      1, (_scroll.offset + _viewerHeight * .075).clamp(0.0, render.size.height).toDouble(),
    )).offset;
    return _navigation.atOffset(offset);
  }

  void _seek(int delta) => _seekTo(_focusIndex + delta);
  void _seekParagraph(int direction) => _seekTo(_navigation.paragraph(_focusIndex, direction));
  void _undoSeek() {
    final target = _undoIndex;
    if (target != null) _seekTo(target);
  }
  void _setFont(double value) {
    setState(() => _fontSize = value.clamp(12, 200).toDouble());
    final size = _fontSize;
    _fontSaveQueue = _fontSaveQueue.catchError((Object _) {}).then((_) => _repository.saveFontSize(size));
    unawaited(_fontSaveQueue.catchError((Object _) {}));
    _scrollToFocus(force: true);
    _broadcast();
  }

  void _seekTo(int index, {bool reposition = true}) {
    if (_matcher.words.isEmpty || !mounted) return;
    final next = index.clamp(0, _matcher.words.length - 1).toInt();
    voiceTrace.add('seek', {'from': _focusIndex, 'to': next});
    if (!reposition && next == _focusIndex) {
      _manualScrolling = false;
      voiceTrace.add('seek_noop', {'index': next});
      return;
    }
    if (next != _focusIndex) _undoIndex = _focusIndex;
    _manualScrolling = false;
    _voiceScrollEpoch++;
    _freezeAutomaticScroll();
    _voiceScrollGate.reset();
    _voiceIsSpeaking = false;
    final anchor = _scrollMode == ScrollMode.voice ? next - 1 : next;
    _tracker = ContextualScriptTracker(_script.text, anchor: anchor);
    _readingCursor.seek(anchor);
    setState(() {
      _activeIndex = anchor;
      _focusIndex = next;
      _highlightIndex = -1;
      _lastRecognizedText = '';
    });
    // Limpa áudio ASR pendente sem interromper o WAV/câmera.
    if (_capture.followingVoice) _capture.resetFollowing();
    if (_speech.running) {
      final generation = ++_seekGeneration;
      _resettingVoice = true;
      unawaited(_speech.reset().catchError((Object _) {}).whenComplete(() {
        if (generation == _seekGeneration) _resettingVoice = false;
      }));
    }
    if (reposition) _scrollToFocus(force: true);
    _broadcast();
  }

  bool _onReaderScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    if ((n is ScrollStartNotification && n.dragDetails != null) ||
        (n is ScrollUpdateNotification && n.dragDetails != null)) {
      if (!_manualScrolling || n is ScrollStartNotification) _voiceScrollEpoch++;
      _manualScrolling = true;
      _stopVoiceMotion();
    } else if (n is ScrollEndNotification && _manualScrolling) {
      final target = _wordAtReadingLine();
      final epoch = ++_voiceScrollEpoch;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _manualScrolling && epoch == _voiceScrollEpoch) _seekTo(target, reposition: false);
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    return false;
  }

  void _selectAt(Offset localPosition) {
    final render = _readerKey.currentContext?.findRenderObject();
    if (render is FlowReaderRender && render.hasSize) {
      _seekTo(_navigation.atOffset(render.getPositionForOffset(localPosition).offset));
    }
  }

  Future<void> _changeScrollMode(ScrollMode mode) async {
    if (_playPending || _switchingVoiceEngine) return;
    if (_recording || _recordingBusy) {
      _notice('Finalize a gravação antes de trocar o modo de leitura.');
      return;
    }
    if (_scrollMode == mode) return;
    await _pause();
    if (!mounted) return;
    setState(() => _scrollMode = mode);
    if (mode == ScrollMode.voice && _foreground) {
      unawaited(_capture.prepareVoice());
    } else {
      await _capture.releasePreparedVoice(reason: 'speed_mode');
      if (!mounted) return;
    }
    _seekTo(_focusIndex);
    _broadcast();
    // Selecionar Voz não inicia o microfone sem o usuário pedir.
    // Use Iniciar por voz para entrar em tela cheia e começar a leitura.
  }

  Future<void> _changeMode(PrompterMode mode) async {
    if (_recording || _recordingBusy || _cameraBusy || _playPending ||
        _switchingVoiceEngine || mode == _mode) return;
    await _pause();
    if (mode == PrompterMode.camera) {
      await _initCamera();
      // Mantém a seleção Voz, agora suportada com o motor PCM local.
    } else {
      final previous = _camera;
      _camera = null;
      await previous?.dispose();
    }
    if (mounted) setState(() => _mode = mode);
    _broadcast();
  }

  Future<void> _initCamera({bool changeLens = false}) async {
    if (!_foreground || _permissionSetupRunning || _cameraBusy || _recording) return;
    setState(() { _cameraBusy = true; _cameraError = null; });
    try {
      if (_cameras.isEmpty) _cameras = await availableCameras();
      if (_cameras.isEmpty) throw StateError('Nenhuma câmera encontrada.');
      CameraDescription selected;
      final old = _camera?.description;
      if (changeLens && old != null) {
        selected = _cameras.firstWhere(
          (camera) => camera.lensDirection != old.lensDirection,
          orElse: () => _cameras.first,
        );
      } else {
        selected = _cameras.firstWhere(
          (camera) => camera.lensDirection == CameraLensDirection.front,
          orElse: () => _cameras.first,
        );
      }
      final previous = _camera;
      _camera = null;
      await previous?.dispose();
      // Crucial: somente SharedAudioCapture abre o microfone.
      final next = CameraController(selected, ResolutionPreset.high, enableAudio: false);
      await next.initialize();
      if (!mounted || !_foreground) { await next.dispose(); return; }
      setState(() => _camera = next);
    } catch (e) {
      if (mounted) setState(() => _cameraError = 'Câmera indisponível: $e');
    } finally {
      if (mounted) setState(() => _cameraBusy = false);
    }
  }

  Future<void> _startRecording() async {
    if (!_foreground || _permissionSetupRunning || _backgroundPause != null) return;
    if (_remoteSavingScript) throw StateError('Aguarde o salvamento do roteiro.');
    if (_recordingBusy || _recording) return;
    if (_mode != PrompterMode.camera || _camera?.value.isInitialized != true) {
      _notice('Abra o modo Câmera e conceda as permissões.');
      throw StateError('Câmera não preparada.');
    }
    _recordingBusy = true;
    _broadcast();
    try {
      _enterFullScreen();
      // No modo voz, prepare o cursor/gate ANTES de abrir o microfone.
      // Assim a primeira fala não é descartada nem tem o VAD apagado.
      if (!_playing && _scrollMode == ScrollMode.voice) {
        await _play();
      }
      if (!_foreground) throw StateError('Aplicativo em segundo plano.');
      await _capture.start(followVoice: _scrollMode == ScrollMode.voice);
      if (!_playing) await _play();
      if (!_foreground || _camera?.value.isInitialized != true) {
        throw StateError('Gravação interrompida ao minimizar.');
      }
      final startBefore = _capture.sampleCount;
      await _camera!.startVideoRecording();
      // Estimativa entre chamada/retorno, não timestamps nativos exatos.
      _recordStartSample = (startBefore + _capture.sampleCount) ~/ 2;
      if (mounted) setState(() => _recording = true);
      _syncScreenAwake();
      _broadcast();
    } catch (e) {
      ++_playGeneration;
      _ticker?.cancel();
      if (mounted) setState(() => _playing = false);
      if (!_recording && _capture.running) await _capture.discard();
      _notice('Não foi possível iniciar a gravação com áudio: $e');
      rethrow;
    } finally {
      _recordingBusy = false;
      _syncScreenAwake();
      _broadcast();
    }
  }

  Future<void> _stopRecording() async {
    if (!_recording || _camera == null || _recordingBusy) return;
    _recordingBusy = true;
    bool videoStopped = false;
    try {
      final stopBefore = _capture.sampleCount;
      final captured = await _camera!.stopVideoRecording();
      videoStopped = true;
      final stopSample = (stopBefore + _capture.sampleCount) ~/ 2;
      final sourceWav = _capture.currentWavPath;
      CapturedAudio? audio;
      late VideoAudioResult composed;
      try {
        audio = await _capture.stop();
        if (audio == null) throw StateError('Áudio do microfone ausente.');
        composed = await VideoAudioComposer.combine(
          silentVideoPath: captured.path,
          audio: audio,
          startSample: _recordStartSample,
          stopSample: stopSample,
        );
      } catch (e) {
        // Nunca descarta o vídeo apenas por erro na transcrição/na faixa PCM.
        try { if (_capture.running) await _capture.stop(); }
        catch (_) { /* a gravação da câmera já terminou */ }
        composed = VideoAudioResult(
          videoPath: captured.path,
          separateAudioPath: sourceWav != null && await File(sourceWav).exists()
              ? sourceWav : null,
          warning: 'A composição falhou; o vídeo foi preservado sem som. $e',
        );
      }
      final saved = await _repository.persistVideo(composed.videoPath);
      String? separateAudio;
      if (composed.separateAudioPath != null &&
          await File(composed.separateAudioPath!).length() > 44) {
        separateAudio = await _repository.persistAudio(composed.separateAudioPath!);
      }
      if (mounted) {
        setState(() { _latestVideo = saved; _latestAudio = separateAudio; });
        if (composed.warning == null) {
          _notice('Vídeo com áudio salvo no aplicativo.');
        } else {
          _notice('Vídeo preservado. Verifique se o áudio foi exportado '
              'separadamente. ${composed.warning}');
        }
      }
      // Limpa apenas arquivos temporários; preserva as cópias persistidas.
      for (final path in <String>{captured.path, composed.videoPath,
        if (audio != null) audio.wavPath,
        if (composed.separateAudioPath != null) composed.separateAudioPath!}) {
        try { if (await File(path).exists()) await File(path).delete(); }
        catch (_) { /* limpeza opcional */ }
      }
    } catch (e) {
      _notice('Falha ao salvar a gravação: $e');
      rethrow;
    } finally {
      _recordingBusy = false;
      if (mounted) setState(() => _recording = _camera?.value.isRecordingVideo ?? false);
      if (videoStopped) await _pause();
      _syncScreenAwake();
      _broadcast();
    }
  }

  Future<void> _toggleVoiceTrace() async {
    if (voiceTrace.enabled) {
      if (_playPending) {
        _notice('Aguarde a inicialização da leitura terminar antes de finalizar o diagnóstico.');
        return;
      }
      if (_playing) await _pause();
      if (_capture.running && !_recording) {
        await _capture.discard(keepPrepared: _foreground && _scrollMode == ScrollMode.voice);
      }
      voiceTrace.add('finish', {'metrics': _capture.voiceMetrics});
      await voiceTrace.stop();
      if (mounted) setState(() {});
      _notice(voiceTrace.audioPath == null
          ? 'Diagnóstico finalizado. Exporte o JSON.'
          : 'Diagnóstico finalizado. Exporte o JSON e o áudio WAV.');
      return;
    }
    if (_playing || _playPending || _recording || _recordingBusy) {
      _notice('Pause a leitura e finalize a gravação da câmera antes de iniciar o diagnóstico.');
      return;
    }
    if (_scrollMode != ScrollMode.voice) {
      await _changeScrollMode(ScrollMode.voice);
      if (!mounted) return;
    }
    final accepted = await showDialog<String>(context: context, builder: (context) =>
      AlertDialog(title: const Text('Diagnóstico de voz'),
        content: const Text('Escolha o tipo de diagnóstico. “Log + áudio original” grava até 4 minutos do PCM16 mono 16 kHz exatamente enviado ao Nemotron. O áudio e o JSON ficam no aparelho e só são compartilhados quando você exportar. Esse modo usa Nemotron streaming, não o reconhecedor nativo do Android. Não grave outras pessoas sem consentimento.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, null), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, 'log'), child: const Text('Somente log')),
          FilledButton(onPressed: () => Navigator.pop(context, 'audio'), child: const Text('Log + áudio original')),
        ]));
    if (accepted == null || !mounted) return;
    try {
      await voiceTrace.start(recordAudio: accepted == 'audio');
    } catch (e) {
      if (mounted) _notice('Não foi possível iniciar o diagnóstico: $e');
      return;
    }
    voiceTrace.add('session_context', {
      'script': _script.text,
      'anchor': _activeIndex,
      'focus': _focusIndex,
      'highlight': _highlightIndex,
      'metrics': _capture.voiceMetrics,
      'voice_model_preloaded': _capture.voicePrepared,
      'mode': _mode.name,
      'audio_capture': accepted == 'audio',
      'audio_source': accepted == 'audio' ? 'exact PCM chunks passed to Nemotron' : null,
    });
    if (_foreground && !_playing && !_playPending) unawaited(_capture.prepareVoice());
    if (mounted) setState(() {});
    _notice(accepted == 'audio'
        ? 'Diagnóstico com áudio iniciado. Pressione Iniciar para começar a leitura.'
        : 'Diagnóstico iniciado. Pressione Iniciar para começar a leitura.');
  }

  Future<void> _exportVoiceTrace() async {
    if (!voiceTrace.hasData) return;
    if (voiceTrace.enabled) {
      _notice('Finalize o diagnóstico antes de exportar.');
      return;
    }
    try {
      final json = voiceTrace.exportJson();
      final dir = await Directory.systemTemp.createTemp('flowtext_trace_');
      final file = await File('${dir.path}/flowtext_build45_log.json').writeAsString(json, flush: true);
      final files = <XFile>[XFile(file.path)];
      final audioPath = voiceTrace.audioPath;
      if (audioPath != null && await File(audioPath).exists() && await File(audioPath).length() > 44) {
        files.add(XFile(audioPath));
      }
      await SharePlus.instance.share(ShareParams(
        files: files,
        text: files.length == 1
            ? 'Diagnóstico FlowText Build 43 (JSON)'
            : 'Diagnóstico FlowText Build 43 (JSON + áudio PCM original)',
      ));
    } catch (e) {
      if (mounted) _notice('Falha ao exportar diagnóstico: $e');
    }
  }

  Future<void> _shareVideo() async {
    if (_latestVideo == null) return;
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(_latestVideo!), if (_latestAudio != null) XFile(_latestAudio!)],
          text: _latestAudio == null
              ? 'Gravação Oitosete FlowText'
              : 'Gravação Oitosete FlowText (vídeo e áudio separados)',
        ),
      );
    } catch (e) {
      _notice('Falha ao exportar gravação: $e');
    }
  }

  Future<void> _onRemoteCommand(String command, dynamic value) async {
    switch (command) {
      case 'play':
        if (_editing) setState(() => _editing = false);
        await _play();
      case 'pause':
        await _pause();
      case 'reset':
        await _restart();
      case 'set_script':
        await _saveRemoteScript(value);
      case 'seek':
        if (value is! num) throw StateError('Posição inválida.');
        _seek(value.toInt().clamp(-100, 100).toInt());
      case 'seek_word':
        if (value is! int) throw StateError('Posição inválida.');
        _seekTo(value);
      case 'seek_paragraph':
        if (value is! int || (value != -1 && value != 1)) throw StateError('Direção inválida.');
        _seekParagraph(value);
      case 'undo_seek':
        _undoSeek();
      case 'set_scroll_mode':
        if (_recording || _recordingBusy) throw StateError('Finalize a gravação antes de trocar de modo.');
        if (value != 'voice' && value != 'speed') throw StateError('Modo inválido.');
        await _changeScrollMode(value == 'voice' ? ScrollMode.voice : ScrollMode.speed);
      case 'set_speed':
        if (value is! num || !value.isFinite) throw StateError('Velocidade inválida.');
        setState(() => _speed = value.toDouble().clamp(10, 140).toDouble());
      case 'set_font_size':
        if (value is! num || !value.isFinite) throw StateError('Fonte inválida.');
        _setFont(value.toDouble());
      case 'set_mirror':
        if (value is! bool) throw StateError('Espelhamento inválido.');
        setState(() => _mirror = value);
      case 'record_start':
        if (!_allowRemoteRecording) {
          throw StateError('Autorize a gravação remota no celular principal.');
        }
        if (mounted && _editing) setState(() => _editing = false);
        await _startRecording();
      case 'record_stop':
        await _stopRecording();
    }
    _broadcast();
  }

  Future<void> _showHostPairing() async {
    _host ??= RemoteHost(
      onCommand: _onRemoteCommand,
      currentState: _snapshot,
      onConnection: (connected) {
        if (!mounted) return;
        setState(() => _remoteConnected = connected);
        _syncScreenAwake();
      },
    );
    try {
      final pairing = await _host!.start();
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) => StatefulBuilder(
          builder: (sheetContext, setSheetState) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Parear controle remoto',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 10),
                const Text('Abra este mesmo aplicativo no segundo celular, '
                    'toque em "Ser controle" e escaneie o código.'),
                const SizedBox(height: 18),
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(10),
                  child: QrImageView(data: pairing.qrData, size: 190),
                ),
                const SizedBox(height: 14),
                const Text('No computador, abra o endereço abaixo e informe o PIN:'),
                const SizedBox(height: 8),
                SelectableText(pairing.webUrl,
                    style: Theme.of(context).textTheme.titleMedium),
                OutlinedButton.icon(
                  icon: const Icon(Icons.copy),
                  label: const Text('Copiar endereço web'),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: pairing.webUrl));
                    if (mounted) _notice('Endereço copiado.');
                  },
                ),
                if (pairing.webHost != null) ...[
                  const Text('Salve este endereço nos favoritos. Se a rede bloquear nomes .local, use o endereço alternativo.'),
                  SelectableText(pairing.fallbackWebUrl),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.copy),
                    label: const Text('Copiar endereço por IP'),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: pairing.fallbackWebUrl));
                      if (mounted) _notice('Endereço por IP copiado.');
                    },
                  ),
                ] else
                  const Text('A porta é fixa quando disponível. Para manter o endereço em todas as sessões, reserve o IP no roteador.'),
                const SizedBox(height: 8),
                const Text('Se mudar de rede, reabra esta tela para consultar o IP atual. '
                    'Com o controle conectado, a tela permanece ligada enquanto o app estiver em primeiro plano.'),
                const Text('QR para abrir no navegador (sem PIN):'),
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(8),
                  child: QrImageView(data: pairing.fallbackWebUrl, size: 132),
                ),
                SelectableText('PIN: ${pairing.pin}',
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 14),
                SwitchListTile(
                  title: const Text('Permitir iniciar gravação remotamente'),
                  subtitle: const Text('Desativado por padrão. O app principal '
                      'precisa estar aberto e com a câmera preparada.'),
                  value: _allowRemoteRecording,
                  onChanged: (value) {
                    setState(() => _allowRemoteRecording = value);
                    setSheetState(() {});
                    _broadcast();
                  },
                ),
                const Text('Somente Wi-Fi de confiança. O tráfego da versão '
                    'experimental ainda não é criptografado.'),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () async {
                    Navigator.pop(sheetContext);
                    await _host?.stop();
                    if (mounted) setState(() => _remoteConnected = false);
                  },
                  icon: const Icon(Icons.link_off),
                  label: const Text('Encerrar pareamento e conexão'),
                ),
              ]),
            ),
          ),
        ),
      );
    } catch (e) {
      _notice('Não foi possível abrir o controle remoto: $e');
    }
  }

  Widget _reader() => LayoutBuilder(
        builder: (context, constraints) {
          _viewerWidth = constraints.maxWidth;
          _viewerHeight = constraints.maxHeight;
          final cameraReady = _mode == PrompterMode.camera &&
              _camera != null && _camera!.value.isInitialized;
          return Stack(fit: StackFit.expand, children: [
            if (cameraReady) CameraPreview(_camera!),
            if (_mode == PrompterMode.camera)
              Container(color: Colors.black.withValues(alpha: .34)),
            if (_mode == PrompterMode.camera && !cameraReady)
              Center(child: TextButton(
                onPressed: _cameraBusy ? null : () => _initCamera(),
                child: Text(_cameraError ?? 'Ativar câmera', textAlign: TextAlign.center),
              )),
            Transform.flip(
              flipX: _mirror,
              child: NotificationListener<ScrollNotification>(
                onNotification: _onReaderScroll,
                child: SingleChildScrollView(
                controller: _scroll,
                physics: const ClampingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(24, _viewerHeight * .3, 24, _viewerHeight * .75),
                child: GestureDetector(
                  onLongPressStart: (details) => _selectAt(details.localPosition),
                  child: FlowReaderText(
                    key: _readerKey,
                    text: _script.text,
                    words: _matcher.words,
                    style: _readingStyle(),
                    highlight: _highlight,
                  ),
                ),
              ),
              ),
            ),
            IgnorePointer(
              child: Align(
                alignment: const Alignment(0, -.25),
                child: Container(height: 2, color: AppColors.brand.withValues(alpha: .45)),
              ),
            ),
            if (_recording)
              const Positioned(
                top: 12, left: 12,
                child: Row(children: [Icon(Icons.fiber_manual_record, color: Colors.redAccent),
                  SizedBox(width: 6), Text('GRAVANDO')]),
              ),
          ]);
        },
      );

  String get _voiceDiagnostics {
    final engine = _speech.running ? 'Reconhecimento nativo' : _capture.activeVoiceEngine;
    String relative(int? at) {
      final onset = _firstVoiceMs;
      if (at == null) return 'aguardando';
      if (onset == null) return '$at ms desde Iniciar';
      if (at < onset) return '${onset - at} ms antes do VAD';
      return '${at - onset} ms após voz';
    }
    return '$engine\n1ª hipótese: ${relative(_firstRawMs)} · $_firstRawHypothesis\n1º match: ${relative(_firstMatchMs)} · $_firstMatchedWord\n1º destaque: ${relative(_firstHighlightMs)} · $_firstHighlightedWord\n${_capture.voiceMetrics}';
  }

  Widget _readerControls() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(child: SegmentedButton<ScrollMode>(
              segments: const [
                ButtonSegment(value: ScrollMode.speed, label: Text('Velocidade'), icon: Icon(Icons.speed)),
                ButtonSegment(value: ScrollMode.voice, label: Text('Voz'), icon: Icon(Icons.mic)),
              ],
              selected: {_scrollMode},
              onSelectionChanged: _recording ? null : (value) {
                _changeScrollMode(value.first);
              },
            )),
            IconButton(
              tooltip: 'Modo espelho',
              isSelected: _mirror,
              onPressed: () { setState(() => _mirror = !_mirror); _broadcast(); },
              icon: const Icon(Icons.flip),
            ),
          ]),
          if (_scrollMode == ScrollMode.voice) ...[
            if (_playing)
              Text(_voiceIsSpeaking
                  ? 'Ouvindo: avanço somente após palavra confirmada'
                  : 'Texto parado na última palavra lida',
                  style: Theme.of(context).textTheme.labelSmall),
            Text('Reconhecimento automático: $_voiceStatus',
                maxLines: 2, textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall),
            if (_playing || _playPending || _firstRawHypothesis.isNotEmpty)
              Text(_voiceDiagnostics, style: Theme.of(context).textTheme.labelSmall),
            if (_lastRecognizedText.isNotEmpty)
              Text('Ouvido: $_lastRecognizedText',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall),
          ],
          if (_scrollMode == ScrollMode.voice)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Text('Pausa automática: última palavra reconhecida.',
                style: TextStyle(fontSize: 12)),
            ),
          Row(children: [
            const Text('A'),
            Expanded(child: Slider(
              min: 12, max: 200, value: _fontSize,
              onChanged: _setFont,
            )),
            Text('${_fontSize.round()}'),
            const SizedBox(width: 8),
            const Icon(Icons.speed, size: 18),
            Expanded(child: Slider(
              min: 10, max: 140, value: _speed,
              onChanged: _scrollMode == ScrollMode.speed ? (value) {
                setState(() => _speed = value);
                _broadcast();
              } : null,
            )),
          ]),
          Row(children: [
            IconButton(tooltip: 'Voltar parágrafo',
                onPressed: () => _seekParagraph(-1), icon: const Icon(Icons.fast_rewind)),
            Expanded(child: FilledButton.icon(
              onPressed: _togglePlayback,
              icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
              label: Text(_playing ? 'Pausar' :
                  _scrollMode == ScrollMode.voice ? 'Iniciar por voz' : 'Iniciar'),
            )),
            IconButton(tooltip: 'Avançar parágrafo',
                onPressed: () => _seekParagraph(1), icon: const Icon(Icons.fast_forward)),
            IconButton(tooltip: 'Reiniciar', onPressed: _restart,
                icon: const Icon(Icons.restart_alt)),
            if (_mode == PrompterMode.camera)
              IconButton(
                tooltip: _recording ? 'Parar gravação' : 'Gravar vídeo',
                icon: Icon(_recording ? Icons.stop_circle : Icons.fiber_manual_record,
                    color: Colors.redAccent),
                onPressed: _recordingBusy ? null : _toggleRecording,
              ),
          ]),
          if (_undoIndex != null)
            TextButton.icon(onPressed: _undoSeek, icon: const Icon(Icons.undo), label: const Text('Desfazer posição')),
          const Text('Arraste o roteiro ou pressione uma palavra para reposicionar.', style: TextStyle(fontSize: 12)),
          if (_latestVideo != null)
            TextButton.icon(
              onPressed: _shareVideo,
              icon: const Icon(Icons.ios_share),
              label: const Text('Exportar última gravação'),
            ),
        ]),
      );

  Widget _fullScreenToolbar() => SafeArea(
        child: Stack(children: [
          Positioned(
            top: 8,
            right: 10,
            child: IconButton.filledTonal(
              tooltip: 'Sair da tela cheia',
              onPressed: _exitFullScreen,
              icon: const Icon(Icons.fullscreen_exit),
            ),
          ),
          if (_undoIndex != null)
            Positioned(right: 10, top: 58, child: IconButton.filledTonal(
              tooltip: 'Desfazer posição', icon: const Icon(Icons.undo), onPressed: _undoSeek)),
          if (_scrollMode == ScrollMode.voice)
            Positioned(
              top: 12,
              left: 12,
              right: 66,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .80),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_voiceStatus, maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                      if (_playing || _playPending || _firstRawHypothesis.isNotEmpty)
                        Text(_voiceDiagnostics, maxLines: 9, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12)),
                      if (_lastRecognizedText.isNotEmpty)
                        Text('Ouvido: $_lastRecognizedText',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
              ),
            ),
          if (_scrollMode == ScrollMode.voice && _highlightIndex >= 0)
            Positioned(
              bottom: 96,
              left: 16,
              right: 16,
              child: IgnorePointer(
                child: Text('Destaque: última palavra lida • pausa por palavra',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: Colors.white70)),
              ),
            ),
          Positioned(
            bottom: 18,
            left: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .88),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(children: [
                IconButton(
                  tooltip: 'Voltar parágrafo',
                  onPressed: () => _seekParagraph(-1),
                  icon: const Icon(Icons.fast_rewind),
                ),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _playPending ? null : _togglePlayback,
                    icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                    label: Text(_playing ? 'Pausar' :
                        _scrollMode == ScrollMode.voice ? 'Iniciar por voz' : 'Iniciar'),
                  ),
                ),
                IconButton(
                  tooltip: 'Avançar parágrafo',
                  onPressed: () => _seekParagraph(1),
                  icon: const Icon(Icons.fast_forward),
                ),
                IconButton(
                  tooltip: 'Voltar ao início do roteiro',
                  onPressed: _playPending ? null : () => _seekTo(0),
                  icon: const Icon(Icons.restart_alt),
                ),
                if (_mode == PrompterMode.camera)
                  IconButton(
                    tooltip: _recording ? 'Parar gravação' : 'Gravar',
                    onPressed: _recordingBusy ? null : _toggleRecording,
                    icon: Icon(_recording ? Icons.stop_circle
                        : Icons.fiber_manual_record, color: Colors.redAccent),
                  ),
              ]),
            ),
          ),
        ]),
      );

  Widget _fullScreenReader() => Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _toggleFullScreenControls,
            child: _reader(),
          ),
          if (_playPending)
            IgnorePointer(
              child: Container(
                color: Colors.black.withValues(alpha: .5),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 14),
                    Text(_scrollMode == ScrollMode.voice
                        ? 'Preparando reconhecimento de voz... Aguarde o leitor ficar livre para falar.'
                        : 'Preparando leitura...'),
                  ]),
                ),
              ),
            ),
          if (_fullScreenControlsVisible) _fullScreenToolbar(),
          if (!_fullScreenControlsVisible)
            Positioned(bottom: 20, left: 12, child: SafeArea(child: IconButton.filledTonal(
              tooltip: 'Repetir parágrafo', icon: const Icon(Icons.replay),
              onPressed: () => _seekParagraph(-1),
            ))),
        ],
      );

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    voiceTrace.add('app_lifecycle', {'state': state.name, 'focus': _focusIndex,
      'highlight': _highlightIndex, 'playing': _playing, 'recording': _recording});
    _syncScreenAwake();
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      unawaited(_saveCheckpoint(force: true));
    }
    if (state == AppLifecycleState.resumed && _host?.isRunning == true) {
      unawaited(_host!.refreshNetwork(forceAnnouncement: true));
    }
    if (state == AppLifecycleState.paused && _backgroundPause == null) {
      // A permissão do sistema pode levar a Activity ao background. Não
      // reinicialize uma sessão ainda inexistente durante o onboarding.
      final pending = _suspendForBackground();
      _backgroundPause = pending;
      unawaited(pending.whenComplete(() {
        if (identical(_backgroundPause, pending)) _backgroundPause = null;
        if (mounted && _foreground) unawaited(_resumeForeground());
      }));
    } else if (state == AppLifecycleState.resumed && _backgroundPause == null) {
      unawaited(_resumeForeground());
    }
  }

  Future<void> _suspendForBackground() async {
    try {
      _resumeCameraPreview = _camera?.value.isInitialized == true;
      // Cancel playback before waiting for idle-model disposal.
      final release = _capture.releasePreparedVoice(reason: 'background');
      if (_recording) { await _stopRecording(); }
      else if (_playing || _playPending || _capture.running) { await _pause(); }
      await release;
      if (_scrollMode == ScrollMode.voice && _highlightIndex > _activeIndex) {
        _activeIndex = _highlightIndex;
        _readingCursor.seek(_activeIndex);
        _tracker = ContextualScriptTracker(_script.text,
          anchor: _activeIndex, highlight: _highlightIndex);
      }
      if (!_recording) {
        final camera = _camera;
        _camera = null;
        await camera?.dispose();
      }
      await _saveCheckpoint(force: true);
    } catch (e) {
      voiceTrace.add('background_suspend_error', {'message': '$e'});
      await _saveCheckpoint(force: true);
    }
  }

  Future<void> _resumeForeground() async {
    if (!mounted || !_foreground || !_scriptLoaded) return;
    if (_fullScreen) {
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky).catchError((Object _) {}));
    }
    if (_scrollMode == ScrollMode.voice && !_playing && !_playPending && !_recording) {
      unawaited(_capture.prepareVoice());
    }
    if (_resumeCameraPreview && _mode == PrompterMode.camera && !_permissionSetupRunning) {
      _resumeCameraPreview = false;
      await _initCamera();
    }
    if (mounted) setState(() {});
  }

  @override
  void didHaveMemoryPressure() {
    // Never interrupt an active recognition or recording for an idle cache.
    voiceTrace.add('app_memory_pressure', {'focus': _focusIndex, 'highlight': _highlightIndex});
    unawaited(_saveCheckpoint(force: true));
    unawaited(_capture.releasePreparedVoice(reason: 'memory_pressure').catchError((Object _) {}));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _checkpointTimer?.cancel();
    _foreground = false;
    _remoteConnected = false;
    _fullScreen = false;
    _playing = false;
    _recording = false;
    _playPending = false;
    _recordingBusy = false;
    _syncScreenAwake();
    _ticker?.cancel();
    _startupLimit?.cancel();
    _voiceMotionTicker.dispose();
    _saveTimer?.cancel();
    _fullScreenControlsTimer?.cancel();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge)
        .catchError((Object _) {}));
    _speech.dispose();
    unawaited(_capture.releasePreparedVoice(reason: 'dispose').catchError((Object _) {}));
    _capture.discard().catchError((Object _) {});
    _host?.stop();
    _camera?.dispose();
    _script.dispose();
    _scroll.dispose();
    _highlight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
    ExcludeFocus(excluding: _opening, child: ExcludeSemantics(
      excluding: _opening, child: IgnorePointer(ignoring: _opening, child: _studio()))),
    if (_opening) widget.startupBuilder!(
      !_scriptLoaded ? 'Abrindo roteiro…' : 'Preparando reconhecimento de voz…',
      _scriptLoaded ? _finishOpening : null,
    ),
  ]);

  Widget _studio() => PopScope(
        canPop: !_fullScreen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _fullScreen) _exitFullScreen();
        },
        child: Scaffold(
          appBar: _fullScreen ? null : AppBar(
            title: const Text('Oitosete FlowText'),
            actions: [
              PopupMenuButton<String>(
                tooltip: 'Diagnóstico de voz', icon: const Icon(Icons.bug_report),
                onSelected: (value) { if (value == 'toggle') { unawaited(_toggleVoiceTrace()); } else { unawaited(_exportVoiceTrace()); } },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'toggle', child: Text(voiceTrace.enabled ? 'Finalizar diagnóstico' : 'Iniciar diagnóstico')),
                  PopupMenuItem(value: 'export', enabled: voiceTrace.hasData && !voiceTrace.enabled, child: const Text('Exportar log + áudio (JSON + WAV')),
                ],
              ),
              if (_remoteConnected)
                const Padding(padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(Icons.cast_connected, color: Colors.greenAccent)),
              if (!_editing)
                IconButton(
                  tooltip: 'Abrir tela cheia',
                  icon: const Icon(Icons.fullscreen),
                  onPressed: () => _enterFullScreen(showControls: true),
                ),
              PopupMenuButton<String>(
                tooltip: 'Controle remoto',
                icon: const Icon(Icons.settings_remote),
                onSelected: (action) {
                  if (action == 'host') {
                    _showHostPairing();
                  } else {
                    Navigator.push(context, MaterialPageRoute(
                      builder: (_) => const RemoteControllerPage(),
                    ));
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'host', child: Text('Exibir QR para ser controlado')),
                  PopupMenuItem(value: 'controller', child: Text('Ser controle de outro aparelho')),
                ],
              ),
              IconButton(
                tooltip: _editing ? 'Abrir leitor' : 'Editar roteiro',
                icon: Icon(_editing ? Icons.chrome_reader_mode : Icons.edit_note),
                onPressed: _recording ? null : () async {
                  await _pause();
                  if (mounted) setState(() => _editing = !_editing);
                },
              ),
            ],
          ),
          body: _fullScreen
              ? _fullScreenReader()
              : SafeArea(child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Row(children: [
                      Expanded(child: ChoiceChip(
                        label: const Text('Leitor externo'),
                        selected: _mode == PrompterMode.external,
                        onSelected: _recording || _recordingBusy ? null :
                            (_) => _changeMode(PrompterMode.external),
                      )),
                      const SizedBox(width: 8),
                      Expanded(child: ChoiceChip(
                        label: const Text('Câmera integrada'),
                        selected: _mode == PrompterMode.camera,
                        onSelected: _recording || _recordingBusy ? null :
                            (_) => _changeMode(PrompterMode.camera),
                      )),
                      if (_mode == PrompterMode.camera)
                        IconButton(
                          tooltip: 'Trocar câmera',
                          onPressed: _recording || _recordingBusy || _cameraBusy ?
                              null : () => _initCamera(changeLens: true),
                          icon: const Icon(Icons.cameraswitch),
                        ),
                    ]),
                  ),
                  Expanded(
                    child: _editing
                        ? Padding(
                            padding: const EdgeInsets.all(12),
                            child: TextField(
                              controller: _script,
                              readOnly: _remoteSavingScript,
                              expands: true,
                              maxLines: null,
                              minLines: null,
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                                labelText: 'Edite seu roteiro (salvo automaticamente)',
                                alignLabelWithHint: true,
                              ),
                            ),
                          )
                        : _reader(),
                  ),
                  if (_editing)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text('Como deseja acompanhar o roteiro?',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(height: 8),
                        SegmentedButton<ScrollMode>(
                          segments: const [
                            ButtonSegment(value: ScrollMode.voice,
                              label: Text('Usar voz'), icon: Icon(Icons.mic)),
                            ButtonSegment(value: ScrollMode.speed,
                              label: Text('Velocidade'), icon: Icon(Icons.speed)),
                          ],
                          selected: {_scrollMode},
                          onSelectionChanged: (value) =>
                              _changeScrollMode(value.first),
                        ),
                        const SizedBox(height: 10),
                        Row(children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: _playPending ? null : _togglePlayback,
                              icon: const Icon(Icons.play_arrow),
                              label: Text(_scrollMode == ScrollMode.voice
                                  ? 'Iniciar por voz' : 'Iniciar leitura'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.outlined(
                            tooltip: 'Abrir leitor em tela cheia',
                            icon: const Icon(Icons.fullscreen),
                            onPressed: () => _enterFullScreen(showControls: true),
                          ),
                        ]),
                      ]),
                    )
                  else
                    _readerControls(),
                ])),
        ),
      );
}
