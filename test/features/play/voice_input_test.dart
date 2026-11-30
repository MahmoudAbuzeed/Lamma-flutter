import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/errors/error_reporter.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/features/play/data/recognition_repository.dart';
import 'package:lamma/features/play/data/voice_capture.dart';
import 'package:lamma/features/play/inputs/voice_input.dart';
import 'package:lamma/shared/audio/sfx_service.dart';

import '../../helpers/pump_screen.dart';

/// The device recognizer, driven by the test through the callbacks it was given.
class _Speech implements SpeechEngine {
  _Speech({
    this.ready = true,
    this.permitted = true,
    this.locales = const ['en-US', 'ar-SA'],
    this.system = 'en-US',
    this.refuse = const {},
  });

  final bool ready;
  final bool permitted;
  final List<String> locales;
  final String? system;

  /// Locales whose recognizer fails to start.
  final Set<String> refuse;
  final listened = <String>[];
  int cancels = 0;
  void Function(SpeechHeard heard)? onResult;
  void Function(String error)? onError;
  void Function()? onDone;

  @override
  Future<bool> initialize() async => ready;

  @override
  Future<bool> hasPermission() async => permitted;

  @override
  Future<List<String>> localeIds() async => locales;

  @override
  Future<String?> systemLocaleId() async => system;

  @override
  Future<void> listen({
    required String localeId,
    required void Function(SpeechHeard heard) onResult,
    required void Function(String error) onError,
    required void Function() onDone,
  }) async {
    listened.add(localeId);
    if (refuse.contains(localeId)) throw StateError('no recognizer for $localeId');
    this.onResult = onResult;
    this.onError = onError;
    this.onDone = onDone;
  }

  @override
  Future<void> cancel() async => cancels++;
}

class _Recorder implements VoiceRecorder {
  _Recorder({this.permitted = true, this.startError, this.recording});

  final bool permitted;
  final Error? startError;
  Uint8List? recording;
  int starts = 0;

  @override
  Future<bool> hasPermission() async => permitted;

  @override
  Future<void> start() async {
    if (startError case final Error e) throw e;
    starts++;
  }

  @override
  Future<Uint8List?> stop() async {
    final r = recording;
    recording = null;
    return r;
  }

  @override
  Future<void> dispose() async {}
}

class _Repo extends Fake implements RecognitionRepository {
  _Repo(this.answer);

  final Future<Recognition> Function() answer;
  int calls = 0;

  @override
  Future<Recognition> voice({
    required String audioBase64,
    required String mime,
    String? lang,
    String? quizId,
    int? version,
    String? itemId,
  }) {
    calls++;
    return answer();
  }
}

class _Sfx extends Fake implements SfxService {
  final played = <Sfx>[];
  int reclaims = 0;

  @override
  Future<void> reclaimSession() async => reclaims++;

  @override
  Future<void> play(Sfx sfx, {double volume = 1, double rate = 1}) async => played.add(sfx);
}

ApiHttpError _http(int status, String code) => ApiHttpError(
  ErrorEnvelope.fromJson({'code': code, 'message': 'server words'}, fallbackStatus: status),
);

final _wav = Uint8List.fromList(List.filled(64, 1));

typedef _Sheet = ({_Sfx sfx, List<Map<String, dynamic>> reports, bool? Function() result});

/// Opens the voice sheet over a page; the answer "القاهرة" is the only hit.
Future<_Sheet> _open(
  WidgetTester tester, {
  required _Speech speech,
  _Recorder? recorder,
  _Repo? repo,
  String lang = 'ar-EG',
}) async {
  final sfx = _Sfx();
  final reports = <Map<String, dynamic>>[];
  bool? result;
  await pumpScreen(
    tester,
    Builder(
      builder: (context) => Center(
        child: TextButton(
          onPressed: () async => result = await showVoiceInput(
            context,
            lang: lang,
            onCandidate: (text) => text == 'القاهرة' ? 'q1' : null,
          ),
          child: const Text('speak'),
        ),
      ),
    ),
    overrides: [
      speechEngineProvider.overrideWithValue(speech),
      voiceRecorderFactoryProvider.overrideWithValue(() => recorder ?? _Recorder()),
      recognitionRepositoryProvider.overrideWithValue(
        repo ?? _Repo(() async => (candidates: <String>[], matched: false, matchedText: null)),
      ),
      sfxServiceProvider.overrideWithValue(sfx),
      errorReporterProvider.overrideWithValue(
        ErrorReporter((_, {props}) => reports.add(props ?? const {})),
      ),
    ],
  );
  await tester.tap(find.text('speak'));
  await settle(tester);
  return (sfx: sfx, reports: reports, result: () => result);
}

void main() {
  group('speechLocaleCandidates', () {
    test('iOS lists Arabic as ar-SA only: Egyptian and plain Arabic both get it', () {
      const ios = ['en-US', 'ar-SA', 'fr-FR'];
      expect(speechLocaleCandidates('ar-EG', ios), ['ar-SA']);
      expect(speechLocaleCandidates('ar', ios), ['ar-SA']);
      expect(speechLocaleCandidates('en', ios), ['en-US']);
    });

    test('the exact region comes first, then the usual one', () {
      const ios = ['ar-EG', 'ar-SA', 'en-GB', 'en-US'];
      expect(speechLocaleCandidates('ar-EG', ios), ['ar-EG', 'ar-SA']);
      expect(speechLocaleCandidates('ar', ios), ['ar-SA', 'ar-EG']);
      expect(speechLocaleCandidates('en', ios), ['en-US', 'en-GB']);
      expect(speechLocaleCandidates('en-GB', ios), ['en-GB', 'en-US']);
    });

    test('Android spells ids with an underscore; they come back as given', () {
      const android = ['ar_EG', 'ar_SA', 'en_US'];
      expect(speechLocaleCandidates('ar-EG', android), ['ar_EG', 'ar_SA']);
      expect(speechLocaleCandidates('ar', android), ['ar_SA', 'ar_EG']);
      expect(speechLocaleCandidates('en', android), ['en_US']);
    });

    test('case and separator do not matter', () {
      expect(speechLocaleCandidates('AR_eg', const ['ar-eg', 'AR-SA']), ['ar-eg', 'AR-SA']);
    });

    test('any other locale of the language, in the platform order', () {
      expect(speechLocaleCandidates('ar-EG', const ['ar-AE', 'en-US', 'ar-QA']), [
        'ar-AE',
        'ar-QA',
      ]);
      expect(speechLocaleCandidates('ar-EG', const ['ar']), ['ar']);
    });

    test("the device's own locale comes last, and only for the same language", () {
      expect(speechLocaleCandidates('ar-EG', const ['en-US']), isEmpty);
      expect(speechLocaleCandidates('ar-EG', const ['en-US'], systemLocale: 'ar-EG'), ['ar-EG']);
      expect(speechLocaleCandidates('ar-EG', const ['ar-SA'], systemLocale: 'ar_JO'), [
        'ar-SA',
        'ar_JO',
      ]);
      expect(speechLocaleCandidates('ar', const ['en-US'], systemLocale: 'en-US'), isEmpty);
    });
  });

  group('voice sheet', () {
    testWidgets('listens in ar-SA on an iOS-style list, shows what it hears, Done answers', (
      tester,
    ) async {
      final speech = _Speech();
      final sheet = await _open(tester, speech: speech);
      expect(speech.listened, ['ar-SA']);
      expect(find.text('Say your answer…'), findsOneWidget);

      speech.onResult!((words: ['القا'], isFinal: false));
      await tester.pump();
      expect(find.text('القا'), findsOneWidget);
      speech.onResult!((words: ['القاهرة', 'القاهره'], isFinal: false));
      await tester.pump();
      expect(find.text('القاهرة'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(sheet.result(), isTrue);
      expect(find.text('Say your answer…'), findsNothing);
      expect(speech.cancels, greaterThan(0));
      expect(sheet.sfx.reclaims, greaterThan(0));
      expect(sheet.sfx.played, [Sfx.correctShort]);
      expect(sheet.reports, isEmpty);
    });

    testWidgets('a locale whose recognizer will not start falls through to the next', (
      tester,
    ) async {
      final speech = _Speech(locales: const ['ar-EG', 'ar-SA'], system: 'ar-EG', refuse: {'ar-EG'});
      final sheet = await _open(tester, speech: speech);
      expect(speech.listened, ['ar-EG', 'ar-SA']);
      expect(find.text('Say your answer…'), findsOneWidget);
      expect(sheet.reports, isEmpty);
    });

    testWidgets('a final result that misses shows it, and Try again listens again', (tester) async {
      final speech = _Speech();
      final sheet = await _open(tester, speech: speech);
      speech.onResult!((words: ['الجيزة'], isFinal: true));
      await tester.pump();
      expect(find.text('Heard: الجيزة'), findsOneWidget);
      expect(sheet.sfx.reclaims, greaterThan(0));

      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(speech.listened, ['ar-SA', 'ar-SA']);
      expect(find.text('Say your answer…'), findsOneWidget);
      speech.onResult!((words: ['القاهرة'], isFinal: true));
      await settle(tester);
      expect(sheet.result(), isTrue);
    });

    testWidgets('a session that ends without words says so instead of hanging', (tester) async {
      final speech = _Speech();
      await _open(tester, speech: speech);
      speech.onDone!();
      await tester.pump();
      expect(find.text("Didn't catch that"), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('after hearing nothing, Cancel closes the sheet without an answer', (tester) async {
      final speech = _Speech();
      final sheet = await _open(tester, speech: speech);
      speech.onDone!();
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(find.text("Didn't catch that"), findsNothing);
      expect(sheet.result(), isFalse);
    });

    testWidgets('a session that never reports its end is ended by the sheet', (tester) async {
      final speech = _Speech();
      await _open(tester, speech: speech);
      speech.onResult!((words: ['الجيزة'], isFinal: false));
      await tester.pump(const Duration(seconds: 11));
      expect(find.text('Heard: الجيزة'), findsOneWidget);
    });

    testWidgets('a refused microphone asks for it in Settings, and OK closes', (tester) async {
      final sheet = await _open(
        tester,
        speech: _Speech(ready: false, permitted: false),
        recorder: _Recorder(permitted: false),
      );
      expect(find.textContaining("Couldn't turn on the mic"), findsOneWidget);
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(sheet.result(), isFalse);
    });

    testWidgets('a recognizer that reports a permission error asks for it too', (tester) async {
      final speech = _Speech();
      await _open(tester, speech: speech);
      speech.onError!('error_permission');
      await tester.pump();
      expect(find.textContaining("Couldn't turn on the mic"), findsOneWidget);
    });

    testWidgets('no recognizer here and none on the server: the feature is off', (tester) async {
      final recorder = _Recorder(recording: _wav);
      final repo = _Repo(() async => throw _http(503, 'SPEECH_UNAVAILABLE'));
      final sheet = await _open(
        tester,
        speech: _Speech(ready: false),
        recorder: recorder,
        repo: repo,
      );
      expect(recorder.starts, 1);
      expect(find.text('Say your answer…'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(repo.calls, 1);
      expect(find.text("This feature isn't available right now"), findsOneWidget);
      expect(sheet.sfx.reclaims, greaterThan(0));
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(sheet.result(), isFalse);
    });

    testWidgets('a busy server says try again, never "Heard: <error>"', (tester) async {
      final repo = _Repo(() async => throw _http(429, 'RATE_LIMITED'));
      await _open(
        tester,
        speech: _Speech(ready: false),
        recorder: _Recorder(recording: _wav),
        repo: repo,
      );
      // The recording stops by itself after five seconds.
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      expect(repo.calls, 1);
      expect(find.text('Slow down a little and try again.'), findsOneWidget);
      expect(find.textContaining('Heard'), findsNothing);
      expect(find.textContaining('server words'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('any other server error is a plain try again', (tester) async {
      await _open(
        tester,
        speech: _Speech(ready: false),
        recorder: _Recorder(recording: _wav),
        repo: _Repo(() async => throw _http(500, 'INTERNAL')),
      );
      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(find.text('Something went wrong, try again.'), findsOneWidget);
      expect(find.textContaining('server words'), findsNothing);
    });

    testWidgets('a recorder that fails to start is reported and leaves a way out', (tester) async {
      final sheet = await _open(
        tester,
        speech: _Speech(ready: false),
        recorder: _Recorder(startError: StateError('mic busy')),
      );
      expect(find.text('Something went wrong, try again.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(sheet.reports.single['source'], 'voice');
      expect(sheet.reports.single['type'], 'StateError');
    });

    testWidgets('an empty recording is "didn\'t catch that", not a stuck sheet', (tester) async {
      final repo = _Repo(() async => (candidates: <String>[], matched: false, matchedText: null));
      await _open(tester, speech: _Speech(ready: false), recorder: _Recorder(), repo: repo);
      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(repo.calls, 0);
      expect(find.text("Didn't catch that"), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('the server hearing the answer closes the sheet with a hit', (tester) async {
      final sheet = await _open(
        tester,
        speech: _Speech(ready: false),
        recorder: _Recorder(recording: _wav),
        repo: _Repo(() async => (candidates: ['القاهرة'], matched: true, matchedText: 'القاهرة')),
      );
      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(sheet.result(), isTrue);
      expect(sheet.sfx.played, [Sfx.correctShort]);
    });
  });
}
