import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/paged.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/socket/game_event.dart';
import '../../quiz/domain/quiz_card.dart';

part 'packs_repository.g.dart';

enum PackStatus { pending, ready, failed, expired }

/// One quiz in a pack. `GENERATED` and `SHELF` quizzes were written by the AI.
class PackItem {
  const PackItem({
    required this.order,
    required this.source,
    required this.quiz,
    this.played = false,
    this.reaction,
  });

  factory PackItem.fromJson(Map<String, dynamic> json) => PackItem(
    order: (json['order'] as num?)?.toInt() ?? 0,
    source: json['source'] as String? ?? 'CATALOGUE',
    quiz: QuizCard.fromJson(json['quiz'] as Map<String, dynamic>),
    played: json['played'] == true,
    reaction: json['reaction'] as String?,
  );

  final int order;
  final String source;
  final QuizCard quiz;
  final bool played;
  final String? reaction;

  bool get isAiWritten => source == 'GENERATED' || source == 'SHELF' || quiz.isAiGenerated;
}

/// `POST /packs/ai` and `GET /packs/ai/:id`.
class AiPack {
  const AiPack({
    required this.id,
    required this.status,
    this.generator,
    this.title = '',
    this.description = '',
    this.theme = const {},
    this.items = const [],
    this.played = 0,
    this.total = 0,
    this.reaction,
    this.degradedReason,
    this.failReason,
    this.expiresAt,
  });

  factory AiPack.fromJson(Map<String, dynamic> json) {
    final progress = (json['progress'] as Map<String, dynamic>?) ?? const {};
    return AiPack(
      id: json['id'] as String,
      status: switch (json['status']) {
        'READY' => PackStatus.ready,
        'FAILED' => PackStatus.failed,
        'EXPIRED' => PackStatus.expired,
        _ => PackStatus.pending,
      },
      generator: json['generator'] as String?,
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      theme: (json['theme'] as Map<String, dynamic>?) ?? const {},
      items:
          (json['items'] as List<dynamic>? ?? const [])
              .map((e) => PackItem.fromJson(e as Map<String, dynamic>))
              .toList()
            ..sort((a, b) => a.order.compareTo(b.order)),
      played: (progress['played'] as num?)?.toInt() ?? 0,
      total: (progress['total'] as num?)?.toInt() ?? 0,
      reaction: json['reaction'] as String?,
      degradedReason: json['degradedReason'] as String?,
      failReason: json['failReason'] as String?,
      expiresAt: DateTime.tryParse('${json['expiresAt']}'),
    );
  }

  final String id;
  final PackStatus status;
  final String? generator;
  final String title;
  final String description;

  /// `{ category, subcategory }`, each with `nameAr` / `nameEn` / `icon` when set.
  final Map<String, dynamic> theme;
  final List<PackItem> items;
  final int played;
  final int total;
  final String? reaction;
  final String? degradedReason;
  final String? failReason;
  final DateTime? expiresAt;
}

class PacksRepository {
  PacksRepository(this._api);

  final ApiClient _api;

  /// 403 `AI_PACKS_OFF` unless the flag is on; 409 `AI_PACK_PENDING` while
  /// one is building.
  Future<AiPack> request({String? lang, String? categoryId, String? difficulty}) => _api.post(
    '/packs/ai',
    data: {'lang': ?lang, 'categoryId': ?categoryId, 'difficulty': ?difficulty},
    parse: (j) => AiPack.fromJson(asJson(j)),
  );

  Future<AiPack> get(String id) =>
      _api.get('/packs/ai/$id', parse: (j) => AiPack.fromJson(asJson(j)));

  Future<Paged<AiPack>> mine({String? cursor}) => _api.get(
    '/packs/ai/mine',
    query: {'cursor': cursor},
    parse: (j) => Paged.fromJson(asJson(j), AiPack.fromJson),
  );

  /// Rates the pack, or one quiz in it with [quizId]. A `down` with
  /// `wrong_answer` or `offensive` on a generated quiz opens a report.
  Future<void> feedback(String id, {required String reaction, String? quizId, String? reason}) =>
      _api.post(
        '/packs/ai/$id/feedback',
        data: {'reaction': reaction, 'quizId': ?quizId, 'reason': ?reason},
        parse: (_) {},
      );
}

@Riverpod(keepAlive: true)
PacksRepository packsRepository(Ref ref) => PacksRepository(ref.watch(apiClientProvider));

@riverpod
Future<Paged<AiPack>> myPacks(Ref ref) => ref.watch(packsRepositoryProvider).mine();

/// A pack that refreshes itself while the AI builds it: every few seconds,
/// and at once on the `pack_ready` / `pack_failed` notification.
@riverpod
class Pack extends _$Pack {
  static const _pollEvery = Duration(seconds: 4);

  @override
  Future<AiPack> build(String id) async {
    final socket = ref.watch(gameSocketProvider);
    if (socket != null) {
      final sub = socket.on<NotifyEvent>().listen((e) {
        if (e.payload['packId'] == id) ref.invalidateSelf();
      });
      ref.onDispose(sub.cancel);
    }
    final pack = await ref.watch(packsRepositoryProvider).get(id);
    if (pack.status == PackStatus.pending) {
      final timer = Timer(_pollEvery, ref.invalidateSelf);
      ref.onDispose(timer.cancel);
    }
    return pack;
  }
}
