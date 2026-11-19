import '../../quiz/domain/quiz_document.dart';
import '../domain/answer_payload.dart';
import '../domain/play_models.dart';

/// The answer given and the right one for one item on the results review, as the player saw
/// them: option, bucket and region names rather than their ids, and only this item's part of
/// a whole-board answer (a SORTABLE `assignments` map or an ORDER_UP `order` list is recorded
/// against every item).
class ReviewAnswerText {
  const ReviewAnswerText({
    required this.item,
    required this.doc,
    required this.trueLabel,
    required this.falseLabel,
    required this.position,
  });

  final QuizItem item;
  final QuizDocument? doc;
  final String trueLabel;
  final String falseLabel;
  final String Function(int n) position;

  /// What the player answered for [item]; null when there is nothing to show.
  String? given(AnswerPayload? payload) {
    final text = switch (payload) {
      null => null,
      TextAnswer(:final text) => text,
      OptionAnswer(:final optionId) => _optionName(optionId),
      TrueFalseAnswer(:final value) => value ? trueLabel : falseLabel,
      RegionAnswer(:final regionId) => _regionName(regionId),
      OrderAnswer(:final order) => switch (order.indexOf(item.id)) {
        -1 => null,
        final i => position(i + 1),
      },
      BucketsAnswer(:final assignments) => _bucketName(assignments[item.id]),
      SliderAnswer(:final value) => _number(value),
      PointAnswer(:final lat, :final lng) => _point(lat, lng),
      EmojiAnswer(:final emoji) => emoji,
    };
    return (text == null || text.trim().isEmpty) ? null : text;
  }

  /// The right answer for [item]; null when the reveal carries nothing showable.
  String? right(Reveal? reveal) {
    if (reveal == null) return null;
    final text =
        reveal.text ??
        _optionName(reveal.optionId) ??
        _bucketName(reveal.bucketId) ??
        (reveal.orderIndex == null ? null : position(reveal.orderIndex! + 1)) ??
        _regionName(reveal.regionId) ??
        reveal.emoji ??
        _value(reveal.value) ??
        reveal.pointText;
    return (text == null || text.trim().isEmpty) ? null : text;
  }

  String? _optionName(String? id) {
    if (id == null) return null;
    for (final o in [...?item.input.options, ...?doc?.pool]) {
      if (o.id == id) return o.text;
    }
    return null;
  }

  String? _bucketName(String? id) {
    if (id == null) return null;
    for (final b in doc?.buckets ?? const <Option>[]) {
      if (b.id == id) return b.text;
    }
    return null;
  }

  /// CLICKABLE answers a pool option id in `regionId`; MAP and PICTURE_CLICK a region id.
  String? _regionName(String? id) {
    if (id == null) return null;
    for (final r in doc?.regions ?? const <Region>[]) {
      if (r.id == id || r.svgId == id) return r.label ?? id;
    }
    for (final o in doc?.pool ?? const <Option>[]) {
      if (o.id == id) return o.text;
    }
    return id;
  }

  String? _value(Object? value) => switch (value) {
    final bool b => b ? trueLabel : falseLabel,
    final num n => _number(n.toDouble()),
    _ => null,
  };

  String _number(double v) {
    final n = v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
    final unit = item.input.range?.unit;
    return (unit == null || unit.isEmpty) ? n : '$n $unit';
  }

  String _point(double lat, double lng) =>
      '📍 ${lat.toStringAsFixed(2)}, ${lng.toStringAsFixed(2)}';
}
