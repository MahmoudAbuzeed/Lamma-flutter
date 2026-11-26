import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/recognition_repository.dart';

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

enum _Phase { starting, listening, sending, heard, unavailable }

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

  final _speech = SpeechToText();
  final _recorder = AudioRecorder();
  _Phase _phase = _Phase.starting;
  String _heard = '';
  Timer? _stopTimer;

  /// Speech locale ids per content language.
  String get _localeId => switch (widget.lang) {
    'en' => 'en_US',
    'ar' => 'ar_SA',
    _ => 'ar_EG',
  };

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _stopTimer?.cancel();
    unawaited(_speech.cancel());
    unawaited(_recorder.dispose());
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _phase = _Phase.starting;
      _heard = '';
    });
    var onDevice = false;
    try {
      onDevice = await _speech.initialize(onError: (_) => _finishOnDevice(const []));
      if (onDevice) {
        final locales = await _speech.locales();
        onDevice = locales.any((l) => l.localeId == _localeId);
      }
    } catch (_) {
      onDevice = false;
    }
    if (!mounted) return;
    if (onDevice) {
      setState(() => _phase = _Phase.listening);
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: _localeId,
          listenFor: const Duration(seconds: 6),
          pauseFor: const Duration(seconds: 2),
          partialResults: true,
          cancelOnError: true,
        ),
        onResult: _onResult,
      );
    } else {
      await _record();
    }
  }

  void _onResult(SpeechRecognitionResult r) {
    if (!mounted) return;
    setState(() => _heard = r.recognizedWords);
    if (r.finalResult) {
      _finishOnDevice([r.recognizedWords, for (final a in r.alternates) a.recognizedWords]);
    }
  }

  void _finishOnDevice(List<String> candidates) {
    if (!mounted || _phase != _Phase.listening) return;
    _tryCandidates(candidates);
  }

  /// Server fallback: record up to five seconds of WAV and send it.
  Future<void> _record() async {
    if (!await _recorder.hasPermission()) {
      if (mounted) setState(() => _phase = _Phase.unavailable);
      return;
    }
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/lamma_voice.wav';
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1),
      path: path,
    );
    if (!mounted) return;
    setState(() => _phase = _Phase.listening);
    _stopTimer = Timer(_maxRecording, _sendRecording);
  }

  Future<void> _sendRecording() async {
    _stopTimer?.cancel();
    final path = await _recorder.stop();
    if (path == null || !mounted) return;
    setState(() => _phase = _Phase.sending);
    try {
      final bytes = await File(path).readAsBytes();
      final r = await ref
          .read(recognitionRepositoryProvider)
          .voice(
            audioBase64: base64Encode(bytes),
            mime: 'audio/wav',
            lang: widget.lang,
            quizId: widget.quizId,
          );
      _tryCandidates([?r.matchedText, ...r.candidates]);
    } on ApiHttpError catch (e) {
      if (!mounted) return;
      if (e.isProviderOff || e.isFlagOff) {
        setState(() => _phase = _Phase.unavailable);
      } else {
        setState(() {
          _phase = _Phase.heard;
          _heard = e.message;
        });
      }
    } on ApiException {
      if (mounted) setState(() => _phase = _Phase.unavailable);
    }
  }

  void _tryCandidates(List<String> candidates) {
    for (final text in candidates) {
      if (text.trim().isEmpty) continue;
      if (widget.onCandidate(text) != null) {
        ref.read(hapticsProvider).correct();
        unawaited(ref.read(sfxServiceProvider).play(Sfx.correctShort));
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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final listening = _phase == _Phase.listening;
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
                _Phase.starting => l10n.loading,
                _Phase.listening => l10n.voiceListening,
                _Phase.sending => l10n.loading,
                _Phase.heard => _heard.isEmpty ? l10n.voiceNothing : l10n.voiceHeard(_heard),
                _Phase.unavailable => l10n.featureOff,
              },
              textAlign: TextAlign.center,
              style: LammaType.titleLg.copyWith(color: c.textPrimary),
            ),
            if (listening && _heard.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_heard, style: LammaType.bodyLg.copyWith(color: c.textSecondary)),
              ),
            const SizedBox(height: LammaSpace.lg),
            if (_phase == _Phase.heard)
              LammaButton(
                label: l10n.retry,
                icon: const Icon(LammaIcons.mic),
                onPressed: () => unawaited(_start()),
              )
            else if (listening && _stopTimer != null)
              LammaButton(
                label: l10n.ok,
                kind: LammaButtonKind.secondary,
                onPressed: () => unawaited(_sendRecording()),
              )
            else if (_phase == _Phase.unavailable)
              LammaButton(
                label: l10n.ok,
                kind: LammaButtonKind.secondary,
                onPressed: () => Navigator.pop(context, false),
              ),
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
