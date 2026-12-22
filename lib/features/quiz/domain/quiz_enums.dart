import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

enum QuizFormat {
  @JsonValue('CLASSIC')
  classic('CLASSIC', '⌨️'),
  @JsonValue('MULTIPLE_CHOICE')
  multipleChoice('MULTIPLE_CHOICE', '🔘'),
  @JsonValue('CLICKABLE')
  clickable('CLICKABLE', '👆'),
  @JsonValue('PICTURE_CLICK')
  pictureClick('PICTURE_CLICK', '🦅'),
  @JsonValue('MAP')
  map('MAP', '🗺️'),
  @JsonValue('GRID')
  grid('GRID', '🔡'),
  @JsonValue('ORDER_UP')
  orderUp('ORDER_UP', '🔢'),
  @JsonValue('SORTABLE')
  sortable('SORTABLE', '🗂️'),
  @JsonValue('SLIDESHOW')
  slideshow('SLIDESHOW', '📽️'),
  @JsonValue('PICTURE_BOX')
  pictureBox('PICTURE_BOX', '🖼️'),
  unknown('UNKNOWN', '❔');

  const QuizFormat(this.wire, this.emoji);

  final String wire;
  final String emoji;

  static QuizFormat fromWire(String? wire) =>
      values.firstWhere((f) => f.wire == wire, orElse: () => unknown);

  /// Formats whose items are answered one at a time (paged renderers).
  bool get isPaged => this == multipleChoice || this == slideshow;

  /// Formats submitted once as a whole-document payload.
  bool get submitsWholeDocument => this == orderUp || this == sortable;
}

enum PromptKind {
  text('text'),
  image('image'),
  audio('audio'),
  tts('tts'),
  emoji('emoji'),
  video('video'),
  unknown('unknown');

  const PromptKind(this.wire);

  final String wire;
}

enum InputKind {
  typed(InputKinds.typed),
  handwriting(InputKinds.handwriting),
  voice(InputKinds.voice),
  mcq(InputKinds.mcq),
  @JsonValue('true_false')
  trueFalse(InputKinds.trueFalse),
  @JsonValue('tap_region')
  tapRegion(InputKinds.tapRegion),
  @JsonValue('drag_order')
  dragOrder(InputKinds.dragOrder),
  @JsonValue('drag_bucket')
  dragBucket(InputKinds.dragBucket),
  slider(InputKinds.slider),
  @JsonValue('point_map')
  pointMap(InputKinds.pointMap),
  emoji(InputKinds.emoji),
  unknown('unknown');

  const InputKind(this.wire);

  final String wire;

  bool get isText => this == typed || this == handwriting || this == voice;

  /// No local hash check: the server decides (tolerance inputs).
  bool get isServerChecked => this == slider || this == pointMap;

  static InputKind fromWire(String? wire) =>
      values.firstWhere((k) => k.wire == wire, orElse: () => unknown);
}

/// `EASY | MEDIUM | HARD | EXPERT` ↔ the contracts [Difficulty].
class DifficultyConverter implements JsonConverter<Difficulty?, String?> {
  const DifficultyConverter();

  @override
  Difficulty? fromJson(String? json) => DifficultyWire.tryParse(json);

  @override
  String? toJson(Difficulty? object) => object?.wire;
}

extension DifficultyMark on Difficulty {
  /// The level it is drawn as; an expert question counts as a hard one.
  PlayDifficulty get mark => switch (this) {
    Difficulty.easy => PlayDifficulty.easy,
    Difficulty.medium => PlayDifficulty.medium,
    Difficulty.hard || Difficulty.expert => PlayDifficulty.hard,
  };
}
