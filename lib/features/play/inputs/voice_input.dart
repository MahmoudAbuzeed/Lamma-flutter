import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_reporter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/recognition_repository.dart';
import '../data/voice_capture.dart';

/// Tries one heard candidate as a typed answer; returns the item id on a hit.
typedef CandidateCheck = String? Function(String text);

/// Speaks an answer. On-device recognition first; when the device cannot
/// recognize this language, a ≤5 s recording goes to `POST /recognition/voice`.
/// Every candidate runs through the same matcher as typing. Returns true on a hit.
Future<bool> showVoiceInput(
  BuildContext context, {
  required String lang,
  required CandidateCheck onCandidate,
  String? quizId,
}) async {
  final hit = await showModalBottomSheet<bool>(
    context: context,
    builder: (_) => _VoiceSheet(lang: lang, onCandidate: onCandidate, quizId: quizId),
  );
  return hit ?? false;
}

enum _Phase { starting, listening, sending, heard, failed }

enum _Failure {
  /// No recognizer on the device and none on the server: nothing to retry.
  unavailable,

  /// The microphone or speech recognition is not allowed: fixed in Settings.
  blocked,
  rateLimited,
  offline,
  timeout,
  error;

  bool get canRetry => this != unavailable && this != blocked;
}

class _VoiceSheet extends ConsumerStatefulWidget {
  const _VoiceSheet({required this.lang, required this.onCandidate, this.quizId});

  final String lang;
  final CandidateCheck onCandidate;
  final String? quizId;

  @override
  ConsumerState<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends ConsumerState<_VoiceSheet> {
  static const _maxRecording = Duration(seconds: 5);

  /// Past the engine's own limits (6 s of listening, 2 s for a final result):
  /// a session that never reports its end is ended here.
  static const _maxListening = Duration(seconds: 10);

  late final SpeechEngine _speech;
  late final VoiceRecorder _recorder;
  late final ErrorReporter _reporter;
  late final SfxService _sfx;

  _Phase _phase = _Phase.starting;
  _Failure? _failure;

  /// Listening on the device rather than recording for the server.
  bool _onDevice = false;

  /// Speech recognition was refused, so a missing server fallback is a
  /// permission to grant rather than a missing feature.
  bool _speechBlocked = false;
  String _heard = '';
  List<String> _best = const [];
  Timer? _stopTimer;
  Timer? _watchdog;

  /// Bumped by every start and by dispose: callbacks of an older attempt see
  /// a different number and do nothing.
  int _session = 0;

  @override
  void initState() {
    super.initState();
    _speech = ref.read(speechEngineProvider);
    _recorder = ref.read(voiceRecorderFactoryProvider)();
    _reporter = ref.read(errorReporterProvider);
    _sfx = ref.read(sfxServiceProvider);
    unawaited(_start());
  }

  @override
  void dispose() {
    _session++;
    _stopTimer?.cancel();
    _watchdog?.cancel();
    unawaited(_releaseAudio(disposing: true));
    super.dispose();
  }

  bool _current(int session) => session == _session && mounted;

  Future<void> _quietly(Future<void> Function() step) async {
    try {
      await step();
    } catch (e, st) {
      _reporter.record(e, st, source: 'voice');
    }
  }

  /// Lets go of the microphone and gives the audio session back to the
  /// game's sounds, which a recognizer or recorder leaves set for recording.
  Future<void> _releaseAudio({bool disposing = false}) async {
    await _quietly(_speech.cancel);
    await _quietly(disposing ? _recorder.dispose : _recorder.stop);
    await _quietly(_sfx.reclaimSession);
  }

  Future<void> _start() async {
    final session = ++_session;
    _stopTimer?.cancel();
    _watchdog?.cancel();
    setState(() {
      _phase = _Phase.starting;
      _failure = null;
      _heard = '';
      _best = const [];
    });
    try {
      Object? refused;
      StackTrace? refusedStack;
      for (final localeId in await _deviceLocales()) {
        if (!_current(session)) return;
        try {
          await _speech.listen(
            localeId: localeId,
            onResult: (heard) => _onHeard(session, heard),
            onError: (error) => _onSpeechError(session, error),
            onDone: () => _finishListening(session),
          );
        } catch (e, st) {
          // The platform lists the device's own locale even when it has no
          // recognizer for it: try the next one.
          refused = e;
          refusedStack = st;
          continue;
        }
        if (!_current(session)) {
          // Closed while the recognizer was starting; the recorder is gone.
          unawaited(_quietly(_speech.cancel).then((_) => _quietly(_sfx.reclaimSession)));
          return;
        }
        setState(() {
          _phase = _Phase.listening;
          _onDevice = true;
        });
        _watchdog = Timer(_maxListening, () => _finishListening(session));
        return;
      }
      if (refused != null) _reporter.record(refused, refusedStack, source: 'voice');
      if (!_current(session)) return;
      await _record(session);
    } catch (e, st) {
      _fail(session, _Failure.error, e, st);
    }
  }

  /// The recognizer locales to try for this content, best first; empty when
  /// the device cannot recognize speech.
  Future<List<String>> _deviceLocales() async {
    try {
      if (!await _speech.initialize()) {
        _speechBlocked = !await _speech.hasPermission();
        return const [];
      }
      return speechLocaleCandidates(
        widget.lang,
        await _speech.localeIds(),
        systemLocale: await _speech.systemLocaleId(),
      );
    } catch (e, st) {
      _reporter.record(e, st, source: 'voice');
      return const [];
    }
  }

  void _onHeard(int session, SpeechHeard heard) {
    if (!_current(session) || _phase != _Phase.listening) return;
    final words = [
      for (final w in heard.words)
        if (w.trim().isNotEmpty) w,
    ];
    if (words.isNotEmpty) {
      setState(() {
        _best = words;
        _heard = words.first;
      });
    }
    if (heard.isFinal) _finishListening(session);
  }

  void _onSpeechError(int session, String error) {
    if (!_current(session) || _phase != _Phase.listening) return;
    if (error.contains('permission')) {
      _fail(session, _Failure.blocked);
    } else {
      _finishListening(session);
    }
  }

  /// Ends on-device listening and tries the best of what was heard so far.
  void _finishListening(int session) {
    if (!_current(session) || _phase != _Phase.listening || !_onDevice) return;
    _watchdog?.cancel();
    try {
      _tryCandidates(_best, released: _releaseAudio());
    } catch (e, st) {
      _fail(session, _Failure.error, e, st);
    }
  }

  /// Server fallback: record up to five seconds of WAV and send it.
  Future<void> _record(int session) async {
    if (!await _recorder.hasPermission()) {
      _fail(session, _Failure.blocked);
      return;
    }
    if (!_current(session)) return;
    await _recorder.start();
    if (!_current(session)) return;
    setState(() {
      _phase = _Phase.listening;
      _onDevice = false;
    });
    _stopTimer = Timer(_maxRecording, () => unawaited(_sendRecording(session)));
  }

  Future<void> _sendRecording(int session) async {
    if (!_current(session) || _phase != _Phase.listening || _onDevice) return;
    _stopTimer?.cancel();
    setState(() => _phase = _Phase.sending);
    try {
      final bytes = await _recorder.stop();
      final released = _releaseAudio();
      if (!_current(session)) return;
      if (bytes == null || bytes.isEmpty) {
        _tryCandidates(const [], released: released);
        return;
      }
      final r = await ref
          .read(recognitionRepositoryProvider)
          .voice(
            audioBase64: base64Encode(bytes),
            mime: 'audio/wav',
            lang: widget.lang,
            quizId: widget.quizId,
          );
      if (!_current(session)) return;
      _tryCandidates([?r.matchedText, ...r.candidates], released: released);
    } on ApiHttpError catch (e) {
      final failure = e.isProviderOff || e.isFlagOff
          ? (_speechBlocked ? _Failure.blocked : _Failure.unavailable)
          : (e.isRateLimited ? _Failure.rateLimited : _Failure.error);
      _fail(session, failure);
    } on ApiNetworkError {
      _fail(session, _Failure.offline);
    } on ApiTimeout {
      _fail(session, _Failure.timeout);
    } catch (e, st) {
      _fail(session, _Failure.error, e, st);
    }
  }

  /// [error] is reported when the failure was not expected.
  void _fail(int session, _Failure failure, [Object? error, StackTrace? stack]) {
    if (error != null) _reporter.record(error, stack, source: 'voice');
    if (!_current(session)) return;
    _stopTimer?.cancel();
    _watchdog?.cancel();
    unawaited(_releaseAudio());
    setState(() {
      _phase = _Phase.failed;
      _failure = failure;
    });
  }

  /// [released] completes once the audio session is the game's again, so
  /// the hit sound plays through it.
  void _tryCandidates(List<String> candidates, {required Future<void> released}) {
    for (final text in candidates) {
      if (text.trim().isEmpty) continue;
      if (widget.onCandidate(text) != null) {
        ref.read(hapticsProvider).correct();
        final sfx = _sfx;
        unawaited(released.then((_) => sfx.play(Sfx.correctShort)));
        SparkleBurst.fromWidget(context);
        Navigator.pop(context, true);
        return;
      }
    }
    setState(() {
      _phase = _Phase.heard;
      _heard = candidates.firstWhere((t) => t.trim().isNotEmpty, orElse: () => '');
    });
  }

  void _done() {
    if (_onDevice) {
      _finishListening(_session);
    } else {
      unawaited(_sendRecording(_session));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final listening = _phase == _Phase.listening;
    final failure = _failure;
    final close = LammaButton(
      label: l10n.cancel,
      kind: LammaButtonKind.secondary,
      onPressed: () => Navigator.pop(context, false),
    );
    // Trying again is offered, never forced: Cancel stays under it.
    final retry = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LammaButton(
          label: l10n.retry,
          icon: const Icon(LammaIcons.mic),
          onPressed: () => unawaited(_start()),
        ),
        const SizedBox(height: LammaSpace.sm),
        close,
      ],
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, LammaSpace.md, LammaSpace.gutter, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: _MicPulse(active: listening)),
            const SizedBox(height: LammaSpace.md),
            Text(
              switch (_phase) {
                _Phase.starting || _Phase.sending => l10n.loading,
                _Phase.listening => l10n.voiceListening,
                _Phase.heard => _heard.isEmpty ? l10n.voiceNothing : l10n.voiceHeard(_heard),
                _Phase.failed => switch (failure) {
                  _Failure.unavailable => l10n.featureOff,
                  _Failure.blocked => l10n.micBlocked,
                  _Failure.rateLimited => l10n.rateLimited,
                  _Failure.offline => l10n.errorNetwork,
                  _Failure.timeout => l10n.errorTimeout,
                  _Failure.error || null => l10n.errorGeneric,
                },
              },
              textAlign: TextAlign.center,
              style: LammaType.titleLg.copyWith(color: c.textPrimary),
            ),
            if (listening && _heard.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _heard,
                  textAlign: TextAlign.center,
                  style: LammaType.bodyLg.copyWith(color: c.textSecondary),
                ),
              ),
            const SizedBox(height: LammaSpace.lg),
            switch (_phase) {
              _Phase.starting || _Phase.sending => close,
              _Phase.listening => LammaButton(label: l10n.done, onPressed: _done),
              _Phase.heard => retry,
              _Phase.failed when failure?.canRetry ?? true => retry,
              _Phase.failed => LammaButton(
                label: l10n.ok,
                kind: LammaButtonKind.secondary,
                onPressed: () => Navigator.pop(context, false),
              ),
            },
          ],
        ),
      ),
    );
  }
}

/// The mic with a soft pulse while listening (static on reduced motion).
class _MicPulse extends StatefulWidget {
  const _MicPulse({required this.active});

  final bool active;

  @override
  State<_MicPulse> createState() => _MicPulseState();
}

class _MicPulseState extends State<_MicPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_MicPulse old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.active && context.motion.decor) {
      if (!_ctrl.isAnimating) _ctrl.repeat(reverse: true);
    } else {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) => Transform.scale(scale: 1 + 0.08 * _ctrl.value, child: child),
      child: Container(
        width: 84,
        height: 84,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.active ? c.coral : c.surfaceRaised,
        ),
        child: Icon(LammaIcons.mic, size: 40, color: widget.active ? c.onCoral : c.textSecondary),
      ),
    );
  }
}
