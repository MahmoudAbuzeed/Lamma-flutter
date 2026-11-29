import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:speech_to_text/speech_to_text.dart';

part 'voice_capture.g.dart';

/// What the recognizer has heard so far: transcriptions, best first.
typedef SpeechHeard = ({List<String> words, bool isFinal});

/// On-device speech recognition as the voice sheet uses it.
abstract interface class SpeechEngine {
  /// False when the device has no recognizer or a permission was refused.
  Future<bool> initialize();

  /// Whether the microphone and speech recognition are both allowed.
  Future<bool> hasPermission();

  /// The recognizer's locale ids, spelled the platform's way.
  Future<List<String>> localeIds();

  /// The device's own locale id.
  Future<String?> systemLocaleId();

  /// Starts a session in [localeId]; throws when no recognizer for it starts.
  /// [onDone] fires when the session is over, after its final result.
  Future<void> listen({
    required String localeId,
    required void Function(SpeechHeard heard) onResult,
    required void Function(String error) onError,
    required void Function() onDone,
  });

  /// Ends the session without a final result.
  Future<void> cancel();
}

/// The microphone for the server fallback: one short WAV at a time.
abstract interface class VoiceRecorder {
  Future<bool> hasPermission();

  Future<void> start();

  /// Ends the recording and hands it over; null when nothing was recorded.
  Future<Uint8List?> stop();

  Future<void> dispose();
}

class DeviceSpeechEngine implements SpeechEngine {
  final SpeechToText _speech = SpeechToText();

  @override
  Future<bool> initialize() => _speech.initialize();

  @override
  Future<bool> hasPermission() => _speech.hasPermission;

  @override
  Future<List<String>> localeIds() async => [for (final l in await _speech.locales()) l.localeId];

  @override
  Future<String?> systemLocaleId() async => (await _speech.systemLocale())?.localeId;

  @override
  Future<void> listen({
    required String localeId,
    required void Function(SpeechHeard heard) onResult,
    required void Function(String error) onError,
    required void Function() onDone,
  }) async {
    // SpeechToText is one instance for the app and takes listeners only on
    // its first initialize, so every session puts its own in place.
    _speech
      ..errorListener = ((e) => onError(e.errorMsg))
      ..statusListener = (status) {
        if (status == SpeechToText.doneStatus) onDone();
      };
    await _speech.listen(
      onResult: (r) => onResult((
        words: [for (final a in r.alternates) a.recognizedWords],
        isFinal: r.finalResult,
      )),
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        listenFor: const Duration(seconds: 6),
        pauseFor: const Duration(seconds: 2),
        partialResults: true,
        cancelOnError: true,
      ),
    );
  }

  @override
  Future<void> cancel() {
    _speech
      ..errorListener = null
      ..statusListener = null;
    return _speech.cancel();
  }
}

class DeviceVoiceRecorder implements VoiceRecorder {
  final _recorder = AudioRecorder();

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  @override
  Future<void> start() async {
    final dir = await getTemporaryDirectory();
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1),
      path: '${dir.path}/lamma_voice.wav',
    );
  }

  @override
  Future<Uint8List?> stop() async {
    final path = await _recorder.stop();
    if (path == null) return null;
    final file = File(path);
    if (!file.existsSync()) return null;
    final bytes = await file.readAsBytes();
    try {
      await file.delete();
    } on FileSystemException {
      // The next recording overwrites it.
    }
    return bytes;
  }

  @override
  Future<void> dispose() => _recorder.dispose();
}

@Riverpod(keepAlive: true)
SpeechEngine speechEngine(Ref ref) => DeviceSpeechEngine();

/// A new recorder for each voice sheet, which disposes it.
@Riverpod(keepAlive: true)
VoiceRecorder Function() voiceRecorderFactory(Ref ref) => DeviceVoiceRecorder.new;

/// The recognizer each content language usually gets on a phone.
const _usualRegion = {'ar': 'sa', 'en': 'us'};

/// The recognizer locales to try for content in [lang], best first.
///
/// iOS spells ids `ar-SA`, Android `ar_EG`, so ids compare by language and
/// region, ignoring case and separator, and come back spelled as given. The
/// exact language and region comes first, then the language's usual
/// recognizer (`ar-SA` for Arabic, `en-US` for English), then the rest of
/// the language in the platform's order, then the device's own locale when it
/// speaks the language. Both platforms list the device locale even when it
/// cannot be recognized, which is why a failed start moves on to the next.
List<String> speechLocaleCandidates(
  String lang,
  Iterable<String> available, {
  String? systemLocale,
}) {
  final want = _localeParts(lang);
  final same = [
    for (final id in available)
      if (_localeParts(id).language == want.language) id,
  ];
  final out = <String>[];
  void add(String? id) {
    if (id != null && !out.contains(id)) out.add(id);
  }

  String? withRegion(String? region) {
    if (region == null) return null;
    for (final id in same) {
      if (_localeParts(id).region == region) return id;
    }
    return null;
  }

  add(withRegion(want.region));
  add(withRegion(_usualRegion[want.language]));
  same.forEach(add);
  if (systemLocale != null && _localeParts(systemLocale).language == want.language) {
    add(systemLocale);
  }
  return out;
}

({String language, String? region}) _localeParts(String id) {
  final parts = id.trim().replaceAll('_', '-').toLowerCase().split('-');
  return (language: parts.first, region: parts.length > 1 ? parts[1] : null);
}
