import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import 'quiz_enums.dart';

part 'quiz_document.freezed.dart';
part 'quiz_document.g.dart';

/// `contracts/schemas/quiz-document.schema.json`. Players receive the
/// sanitized copy (no answers); the studio uses the same model for drafts, so
/// the secret fields exist here as nullables.
@freezed
abstract class QuizDocument with _$QuizDocument {
  const factory QuizDocument({
    @JsonKey(unknownEnumValue: QuizFormat.unknown) required QuizFormat format,
    required DocSettings settings,
    @Default(1) int version,
    List<ColumnDef>? columns,
    @Default(<MediaRef>[]) List<MediaRef> media,
    @Default(<QuizItem>[]) List<QuizItem> items,
    List<Option>? pool,
    ImageBase? image,
    List<Region>? regions,
    String? mapAssetId,
    GridSpec? grid,
    List<Option>? buckets,
  }) = _QuizDocument;

  const QuizDocument._();

  factory QuizDocument.fromJson(Map<String, dynamic> json) => _$QuizDocumentFromJson(json);

  MediaRef? mediaById(String? id) {
    if (id == null) return null;
    for (final m in media) {
      if (m.id == id) return m;
    }
    return null;
  }

  QuizItem? itemById(String id) {
    for (final i in items) {
      if (i.id == id) return i;
    }
    return null;
  }

  List<ColumnDef> get visibleColumns =>
      (columns ?? const []).where((c) => !c.hidden).toList(growable: false);
}

@freezed
abstract class DocSettings with _$DocSettings {
  const factory DocSettings({
    int? timeLimitSec,
    @JsonKey(unknownEnumValue: InputKind.unknown) @Default(InputKind.typed) InputKind defaultInput,
    @JsonKey(unknownEnumValue: InputKind.unknown)
    @Default(<InputKind>[])
    List<InputKind> allowedInputs,
    @Default(true) bool showHints,
    @Default(false) bool shuffleItems,
    @Default(true) bool shuffleOptions,
    Map<String, dynamic>? typedMatching,
    String? layout,
  }) = _DocSettings;

  const DocSettings._();

  factory DocSettings.fromJson(Map<String, dynamic> json) => _$DocSettingsFromJson(json);

  MatchOptions get matchOptions => MatchOptions.fromJson(typedMatching);

  /// A CLASSIC quiz of questions rather than a list: asked one at a time.
  bool get paged => layout == 'paged';

  bool allows(InputKind kind) => allowedInputs.isEmpty || allowedInputs.contains(kind);
}

@freezed
abstract class ColumnDef with _$ColumnDef {
  const factory ColumnDef({
    required String key,
    required String label,
    @Default(false) bool hidden,
  }) = _ColumnDef;

  factory ColumnDef.fromJson(Map<String, dynamic> json) => _$ColumnDefFromJson(json);
}

@freezed
abstract class MediaRef with _$MediaRef {
  const factory MediaRef({
    required String id,
    String? assetId,
    String? kind,
    String? alt,
    int? startMs,
    int? endMs,
  }) = _MediaRef;

  factory MediaRef.fromJson(Map<String, dynamic> json) => _$MediaRefFromJson(json);
}

@freezed
abstract class Option with _$Option {
  const factory Option({required String id, String? text, String? mediaId}) = _Option;

  factory Option.fromJson(Map<String, dynamic> json) => _$OptionFromJson(json);
}

@freezed
abstract class ImageBase with _$ImageBase {
  const factory ImageBase({String? mediaId, double? width, double? height}) = _ImageBase;

  factory ImageBase.fromJson(Map<String, dynamic> json) => _$ImageBaseFromJson(json);
}

@freezed
abstract class Region with _$Region {
  const factory Region({required String id, String? svgId, RegionShape? shape, String? label}) =
      _Region;

  factory Region.fromJson(Map<String, dynamic> json) => _$RegionFromJson(json);
}

/// rect: x,y,w,h · circle: x,y (center), r · polygon: points [[x,y]…]; all in image pixels.
@freezed
abstract class RegionShape with _$RegionShape {
  const factory RegionShape({
    required String type,
    double? x,
    double? y,
    double? w,
    double? h,
    double? r,
    List<List<double>>? points,
  }) = _RegionShape;

  factory RegionShape.fromJson(Map<String, dynamic> json) => _$RegionShapeFromJson(json);
}

@freezed
abstract class QuizItem with _$QuizItem {
  const factory QuizItem({
    required String id,
    required ItemPrompt prompt,
    required ItemInput input,
    String? hint,
    String? explanation,
    @DifficultyConverter() Difficulty? difficulty,
    @Default(false) bool extra,
    String? group,
    Map<String, String>? columns,
    String? mediaId,
    // Authoring-only fields, stripped from the player copy.
    AnswerSpecModel? answer,
    String? poolOptionId,
    String? regionId,
    int? orderIndex,
    String? bucketId,
    List<List<int>>? gridCells,
  }) = _QuizItem;

  factory QuizItem.fromJson(Map<String, dynamic> json) => _$QuizItemFromJson(json);
}

@freezed
abstract class ItemPrompt with _$ItemPrompt {
  const factory ItemPrompt({
    @JsonKey(unknownEnumValue: PromptKind.unknown) required PromptKind kind,
    String? text,
    String? mediaId,
    String? ttsVoice,
    int? durationMs,
  }) = _ItemPrompt;

  factory ItemPrompt.fromJson(Map<String, dynamic> json) => _$ItemPromptFromJson(json);
}

@freezed
abstract class ItemInput with _$ItemInput {
  const factory ItemInput({
    @JsonKey(unknownEnumValue: InputKind.unknown) required InputKind kind,
    List<Option>? options,
    SliderRange? range,
    ToleranceSpec? tolerance,
    List<String>? emojiOptions,
    // Authoring-only.
    String? correctOptionId,
    bool? correct,
    double? correctValue,
    GeoPoint? correctPoint,
    String? correctEmoji,
  }) = _ItemInput;

  factory ItemInput.fromJson(Map<String, dynamic> json) => _$ItemInputFromJson(json);
}

@freezed
abstract class SliderRange with _$SliderRange {
  const factory SliderRange({
    required double min,
    required double max,
    double? step,
    String? unit,
  }) = _SliderRange;

  factory SliderRange.fromJson(Map<String, dynamic> json) => _$SliderRangeFromJson(json);
}

@freezed
abstract class ToleranceSpec with _$ToleranceSpec {
  const factory ToleranceSpec({double? abs, double? pct, double? km}) = _ToleranceSpec;

  factory ToleranceSpec.fromJson(Map<String, dynamic> json) => _$ToleranceSpecFromJson(json);
}

@freezed
abstract class GeoPoint with _$GeoPoint {
  const factory GeoPoint({required double lat, required double lng}) = _GeoPoint;

  factory GeoPoint.fromJson(Map<String, dynamic> json) => _$GeoPointFromJson(json);
}

@freezed
abstract class AnswerSpecModel with _$AnswerSpecModel {
  const factory AnswerSpecModel({
    required String canonical,
    @Default(<String>[]) List<String> aliases,
    String? display,
  }) = _AnswerSpecModel;

  const AnswerSpecModel._();

  factory AnswerSpecModel.fromJson(Map<String, dynamic> json) => _$AnswerSpecModelFromJson(json);

  AnswerSpec get spec => AnswerSpec(canonical: canonical, aliases: aliases);
}

@freezed
abstract class GridSpec with _$GridSpec {
  const factory GridSpec({
    required int rows,
    required int cols,
    @Default(<GridCell>[]) List<GridCell> cells,
    GridClues? clues,
  }) = _GridSpec;

  factory GridSpec.fromJson(Map<String, dynamic> json) => _$GridSpecFromJson(json);
}

@freezed
abstract class GridCell with _$GridCell {
  const factory GridCell({
    required int row,
    required int col,
    @Default(false) bool block,
    int? number,
    String? answer,
  }) = _GridCell;

  factory GridCell.fromJson(Map<String, dynamic> json) => _$GridCellFromJson(json);
}

@freezed
abstract class GridClues with _$GridClues {
  const factory GridClues({
    @Default(<Clue>[]) List<Clue> across,
    @Default(<Clue>[]) List<Clue> down,
  }) = _GridClues;

  factory GridClues.fromJson(Map<String, dynamic> json) => _$GridCluesFromJson(json);
}

@freezed
abstract class Clue with _$Clue {
  const factory Clue({required int number, required String text, required String itemId}) = _Clue;

  factory Clue.fromJson(Map<String, dynamic> json) => _$ClueFromJson(json);
}

/// A choice question that can be answered by typing: every choice is words, not a picture.
bool typableChoices(QuizItem item) {
  if (item.input.kind != InputKind.mcq) return false;
  final options = item.input.options ?? const <Option>[];
  return options.length >= 2 &&
      options.every((o) => o.mediaId == null && (o.text?.trim().isNotEmpty ?? false));
}
