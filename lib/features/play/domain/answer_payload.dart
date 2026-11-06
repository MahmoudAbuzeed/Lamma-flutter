/// What the client sends for one item, by `input.kind` (handoff §5.2).
sealed class AnswerPayload {
  const AnswerPayload();

  /// Reads a payload back (the `myAnswer.payload` of a match snapshot); null
  /// when the shape is unknown.
  static AnswerPayload? fromJson(Map<String, dynamic> json) {
    final value = json['value'];
    return switch (json) {
      {'text': final String t} => TextAnswer(t),
      {'optionId': final String o} => OptionAnswer(o),
      {'regionId': final String r} => RegionAnswer(r),
      {'order': final List<dynamic> o} => OrderAnswer(o.cast<String>()),
      {'assignments': final Map<String, dynamic> a} => BucketsAnswer(a.cast<String, String>()),
      {'lat': final num lat, 'lng': final num lng} => PointAnswer(lat.toDouble(), lng.toDouble()),
      {'emoji': final String e} => EmojiAnswer(e),
      _ when value is bool => TrueFalseAnswer(value),
      _ when value is num => SliderAnswer(value.toDouble()),
      _ => null,
    };
  }

  Map<String, dynamic> toJson();
}

class TextAnswer extends AnswerPayload {
  const TextAnswer(this.text);

  final String text;

  @override
  Map<String, dynamic> toJson() => {'text': text};
}

class OptionAnswer extends AnswerPayload {
  const OptionAnswer(this.optionId);

  final String optionId;

  @override
  Map<String, dynamic> toJson() => {'optionId': optionId};
}

class TrueFalseAnswer extends AnswerPayload {
  const TrueFalseAnswer(this.value);

  final bool value;

  @override
  Map<String, dynamic> toJson() => {'value': value};
}

class RegionAnswer extends AnswerPayload {
  const RegionAnswer(this.regionId);

  /// Region id, or the pool option id for CLICKABLE.
  final String regionId;

  @override
  Map<String, dynamic> toJson() => {'regionId': regionId};
}

class OrderAnswer extends AnswerPayload {
  const OrderAnswer(this.order);

  final List<String> order;

  @override
  Map<String, dynamic> toJson() => {'order': order};
}

class BucketsAnswer extends AnswerPayload {
  const BucketsAnswer(this.assignments);

  final Map<String, String> assignments;

  @override
  Map<String, dynamic> toJson() => {'assignments': assignments};
}

class SliderAnswer extends AnswerPayload {
  const SliderAnswer(this.value);

  final double value;

  @override
  Map<String, dynamic> toJson() => {'value': value};
}

class PointAnswer extends AnswerPayload {
  const PointAnswer(this.lat, this.lng);

  final double lat;
  final double lng;

  @override
  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng};
}

class EmojiAnswer extends AnswerPayload {
  const EmojiAnswer(this.emoji);

  final String emoji;

  @override
  Map<String, dynamic> toJson() => {'emoji': emoji};
}
