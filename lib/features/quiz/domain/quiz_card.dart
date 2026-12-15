import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import 'quiz_enums.dart';

part 'quiz_card.freezed.dart';
part 'quiz_card.g.dart';

/// The quiz card as listed by `GET /quizzes`, `discover`, `search`, `daily`.
/// Most fields default so the shorter embedded cards parse too.
@freezed
abstract class QuizCard with _$QuizCard {
  const factory QuizCard({
    required String id,
    required String title,
    String? description,
    @Default('ar-EG') String lang,
    @JsonKey(unknownEnumValue: QuizFormat.unknown) @Default(QuizFormat.unknown) QuizFormat format,
    String? categoryId,
    String? subcategoryId,
    @Default(<String>[]) List<String> tags,
    @DifficultyConverter() Difficulty? difficulty,
    String? status,
    String? defaultModeId,
    int? publishedVersion,
    @Default(0) int itemCount,

    /// Questions in a round when the quiz is a topic: the server deals that many from the
    /// pool each play, and [itemCount] is then the size of the pool. Null for a quiz that
    /// plays all its questions.
    int? drawCount,
    @Default(0) int estimatedSeconds,
    String? coverMediaId,
    String? coverUrl,
    @Default(false) bool isAiGenerated,

    /// A premium pack: listed for everyone, played by a plan that opens premium packs.
    @Default(false) bool isPremium,
    @Default(0) int plays,
    @Default(0) int finishes,
    double? avgScorePct,
    @Default(0) int ratingSum,
    @Default(0) int ratingCount,
    @Default(0) int favoritesCount,
    @Default(0) int commentsCount,
    DateTime? publishedAt,
    DateTime? featuredAt,
    DateTime? createdAt,
    Author? author,
    TaxonomyRef? category,
    TaxonomyRef? subcategory,
  }) = _QuizCard;

  const QuizCard._();

  factory QuizCard.fromJson(Map<String, dynamic> json) => _$QuizCardFromJson(json);

  double get rating => ratingCount == 0 ? 0 : ratingSum / ratingCount;

  bool get isFixture => tags.any((t) => t.startsWith('fixture:'));

  /// A topic: a pool of questions played a round at a time.
  bool get isBank => drawCount != null;

  /// The author's description, or null when it is empty or only repeats the title.
  String? get about {
    final d = description?.trim();
    if (d == null || d.isEmpty || d == title.trim()) return null;
    return d;
  }

  /// Minutes shown on the card, never below one.
  int get minutes => (estimatedSeconds / 60).ceil().clamp(1, 999);
}

@freezed
abstract class Author with _$Author {
  const factory Author({
    required String id,
    @Default('') String name,
    String? username,
    String? avatarUrl,
  }) = _Author;

  factory Author.fromJson(Map<String, dynamic> json) => _$AuthorFromJson(json);
}

@freezed
abstract class TaxonomyRef with _$TaxonomyRef {
  const factory TaxonomyRef({
    required String id,
    required String slug,
    @Default('') String nameAr,
    @Default('') String nameEn,
    String? name,
    String? icon,
  }) = _TaxonomyRef;

  const TaxonomyRef._();

  factory TaxonomyRef.fromJson(Map<String, dynamic> json) => _$TaxonomyRefFromJson(json);

  String localized(bool arabic) => name ?? (arabic ? nameAr : nameEn);
}
