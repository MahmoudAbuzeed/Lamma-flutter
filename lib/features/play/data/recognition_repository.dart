import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/providers/core_providers.dart';

part 'recognition_repository.g.dart';

/// What the server heard or read: candidates best first, and whether one of
/// them matched the item (when `quizId` + `itemId` were sent).
typedef Recognition = ({List<String> candidates, bool matched, String? matchedText});

/// Server fallbacks for voice and handwriting (`POST /recognition/*`). Both
/// answer 503 when the provider is off, which callers treat as "unavailable".
class RecognitionRepository {
  RecognitionRepository(this._api);

  final ApiClient _api;

  Future<Recognition> voice({
    required String audioBase64,
    required String mime,
    String? lang,
    String? quizId,
    int? version,
    String? itemId,
  }) => _api.post(
    '/recognition/voice',
    data: {
      'audioBase64': audioBase64,
      'mime': mime,
      'lang': ?lang,
      'quizId': ?quizId,
      'version': ?version,
      'itemId': ?itemId,
    },
    parse: (j) => _parse(asJson(j)),
  );

  Future<Recognition> handwriting({
    required String imageBase64,
    required String mime,
    String? lang,
    String? quizId,
    int? version,
    String? itemId,
  }) => _api.post(
    '/recognition/handwriting',
    data: {
      'imageBase64': imageBase64,
      'mime': mime,
      'lang': ?lang,
      'quizId': ?quizId,
      'version': ?version,
      'itemId': ?itemId,
    },
    parse: (j) => _parse(asJson(j)),
  );

  static Recognition _parse(Map<String, dynamic> m) => (
    candidates: [
      for (final c in (m['candidates'] as List<dynamic>? ?? const []))
        if (c is Map && (c['text'] as String?)?.isNotEmpty == true) c['text'] as String,
    ],
    matched: m['matched'] == true,
    matchedText: m['matchedText'] as String?,
  );
}

@Riverpod(keepAlive: true)
RecognitionRepository recognitionRepository(Ref ref) =>
    RecognitionRepository(ref.watch(apiClientProvider));
