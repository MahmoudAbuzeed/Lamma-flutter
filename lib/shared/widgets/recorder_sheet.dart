import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/theme.dart';
import 'lamma_button.dart';

/// Records mono sound until the user stops or [maxDuration] passes: 16 kHz WAV, or with
/// [compressed] an M4A small enough to travel with a sticker.
/// Returns the bytes, or null when cancelled or the mic is not allowed.
Future<Uint8List?> showRecorderSheet(
  BuildContext context, {
  Duration maxDuration = const Duration(seconds: 60),
  String? prompt,
  bool compressed = false,
}) {
  return showModalBottomSheet<Uint8List>(
    context: context,
    isDismissible: false,
    builder: (_) =>
        _RecorderSheet(maxDuration: maxDuration, prompt: prompt, compressed: compressed),
  );
}

class _RecorderSheet extends StatefulWidget {
  const _RecorderSheet({required this.maxDuration, required this.compressed, this.prompt});

  final Duration maxDuration;
  final bool compressed;
  final String? prompt;

  @override
  State<_RecorderSheet> createState() => _RecorderSheetState();
}

class _RecorderSheetState extends State<_RecorderSheet> {
  final _recorder = AudioRecorder();
  final _elapsed = ValueNotifier<Duration>(Duration.zero);
  Timer? _ticker;
  bool _denied = false;
  bool _recording = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _elapsed.dispose();
    unawaited(_recorder.dispose());
    super.dispose();
  }

  Future<void> _start() async {
    if (!await _recorder.hasPermission()) {
      if (mounted) setState(() => _denied = true);
      return;
    }
    final dir = await getTemporaryDirectory();
    await (widget.compressed
        ? _recorder.start(
            const RecordConfig(bitRate: 64000, numChannels: 1),
            path: '${dir.path}/lamma_recording.m4a',
          )
        : _recorder.start(
            const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1),
            path: '${dir.path}/lamma_recording.wav',
          ));
    if (!mounted) return;
    setState(() => _recording = true);
    final started = DateTime.now();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      _elapsed.value = DateTime.now().difference(started);
      if (_elapsed.value >= widget.maxDuration) unawaited(_stop(keep: true));
    });
  }

  Future<void> _stop({required bool keep}) async {
    _ticker?.cancel();
    final path = await _recorder.stop();
    if (!mounted) return;
    if (!keep || path == null) {
      Navigator.pop(context);
      return;
    }
    final bytes = await File(path).readAsBytes();
    if (mounted) Navigator.pop(context, bytes);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LammaIcons.mic, size: 48, color: _recording ? c.coral : c.textMuted),
            const SizedBox(height: 8),
            if (widget.prompt != null)
              Text(
                widget.prompt!,
                textAlign: TextAlign.center,
                style: LammaType.bodyMd.copyWith(color: c.textSecondary),
              ),
            const SizedBox(height: 8),
            if (_denied)
              Text(l10n.featureOff, style: LammaType.titleMd.copyWith(color: c.textPrimary))
            else
              ValueListenableBuilder<Duration>(
                valueListenable: _elapsed,
                builder: (_, d, _) => Text(
                  '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}'
                  ' / ${widget.maxDuration.inMinutes}:'
                  '${(widget.maxDuration.inSeconds % 60).toString().padLeft(2, '0')}',
                  textDirection: TextDirection.ltr,
                  style: LammaType.numberTimer.copyWith(color: c.textPrimary),
                ),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: LammaButton(
                    label: l10n.cancel,
                    kind: LammaButtonKind.ghost,
                    onPressed: () => unawaited(_stop(keep: false)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: LammaButton(
                    label: l10n.ok,
                    onPressed: _recording ? () => unawaited(_stop(keep: true)) : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
