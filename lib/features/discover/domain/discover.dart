import 'package:freezed_annotation/freezed_annotation.dart';

import '../../quiz/domain/quiz_card.dart';

part 'discover.freezed.dart';
part 'discover.g.dart';

/// `GET /discover`: the home rails.
@freezed
abstract class DiscoverFeed with _$DiscoverFeed {
  const factory DiscoverFeed({
    @Default(<QuizCard>[]) List<QuizCard> featured,
    @Default(<QuizCard>[]) List<QuizCard> popular,
    @JsonKey(name: 'new') @Default(<QuizCard>[]) List<QuizCard> newest,
    @Default(<QuizCard>[]) List<QuizCard> nearYou,
    @Default(<QuizCard>[]) List<QuizCard> forYou,
  }) = _DiscoverFeed;

  factory DiscoverFeed.fromJson(Map<String, dynamic> json) => _$DiscoverFeedFromJson(json);
}

@freezed
abstract class Category with _$Category {
  const factory Category({
    required String id,
    required String slug,
    @Default('') String nameAr,
    @Default('') String nameEn,
    String? name,
    String? icon,
    @Default(0) int order,
    @Default(<Subcategory>[]) List<Subcategory> subcategories,
  }) = _Category;

  const Category._();

  factory Category.fromJson(Map<String, dynamic> json) => _$CategoryFromJson(json);

  String localized(bool arabic) => name ?? (arabic ? nameAr : nameEn);
}

@freezed
abstract class Subcategory with _$Subcategory {
  const factory Subcategory({
    required String id,
    required String slug,
    @Default('') String nameAr,
    @Default('') String nameEn,
    String? name,
    @Default(0) int order,
  }) = _Subcategory;

  const Subcategory._();

  factory Subcategory.fromJson(Map<String, dynamic> json) => _$SubcategoryFromJson(json);

  String localized(bool arabic) => name ?? (arabic ? nameAr : nameEn);
}

@freezed
abstract class MapAsset with _$MapAsset {
  const factory MapAsset({
    required String id,
    required String slug,
    @Default('') String nameAr,
    @Default('') String nameEn,
    String? name,
    @Default(false) bool isBundled,
    String? svgUrl,
    Map<String, dynamic>? regions,
  }) = _MapAsset;

  factory MapAsset.fromJson(Map<String, dynamic> json) => _$MapAssetFromJson(json);
}

/// `GET /creators/:username`.
@freezed
abstract class CreatorPage with _$CreatorPage {
  const factory CreatorPage({
    required String id,
    @Default('') String name,
    String? username,
    String? avatarUrl,
    String? bio,
    String? country,
    @Default(0) int trustLevel,
    @Default(<QuizCard>[]) List<QuizCard> quizzes,
    Map<String, dynamic>? totals,
  }) = _CreatorPage;

  factory CreatorPage.fromJson(Map<String, dynamic> json) => _$CreatorPageFromJson(json);
}
