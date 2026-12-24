import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show normalize;

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../play/domain/answer_payload.dart';
import '../../../quiz/domain/quiz_document.dart';
import '../../domain/match_models.dart';
import '../party/party_format.dart';

/// One answer and everyone of the side who suggested it.
class SuggestionGroup {
  const SuggestionGroup(this.payload, this.userIds);

  final Map<String, dynamic> payload;
  final List<String> userIds;
}

/// Two payloads that say the same: typed text is compared as the server folds
/// it, so «القاهرة» and «القاهره» count as one suggestion.
bool sameAnswer(Map<String, dynamic>? a, Map<String, dynamic>? b) =>
    a != null && b != null && _keyOf(a) == _keyOf(b);

String _keyOf(Map<String, dynamic> payload) {
  final text = payload['text'];
  if (text is String) return 'text:${normalize(text)}';
  final keys = payload.keys.toList()..sort();
  return jsonEncode([
    for (final k in keys) [k, payload[k]],
  ]);
}

/// What a side suggested, the most suggested answer first; level ones keep
/// the order they came in.
List<SuggestionGroup> groupSuggestions(Map<String, Map<String, dynamic>> suggestions) {
  final groups = <String, SuggestionGroup>{};
  for (final MapEntry(key: userId, value: payload) in suggestions.entries) {
    groups.putIfAbsent(_keyOf(payload), () => SuggestionGroup(payload, [])).userIds.add(userId);
  }
  final indexed = groups.values.indexed.toList()
    ..sort((a, b) {
      final byCount = b.$2.userIds.length.compareTo(a.$2.userIds.length);
      return byCount != 0 ? byCount : a.$1.compareTo(b.$1);
    });
  return [for (final (_, g) in indexed) g];
}

/// An answer as the others see it: its words, or the picture of a choice that has none.
class AnswerFace extends StatelessWidget {
  const AnswerFace({
    required this.item,
    required this.payload,
    super.key,
    this.style,
    this.maxLines = 2,
  });

  final MatchItem? item;
  final Map<String, dynamic>? payload;
  final TextStyle? style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ink = style ?? LammaType.titleMd.copyWith(color: c.textPrimary);
    final raw = payload;
    if (raw == null) {
      return Text(context.l10n.teamNoAnswer, style: ink.copyWith(color: c.textMuted));
    }
    final picture = _pictureOf(raw);
    if (picture != null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(LammaRadius.sm),
          child: NetPicture(picture, width: 72, height: 48),
        ),
      );
    }
    return EmojiText(
      describeAnswer(item, raw) ?? '',
      style: ink,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }

  String? _pictureOf(Map<String, dynamic> raw) {
    final answer = AnswerPayload.fromJson(raw);
    if (answer is! OptionAnswer) return null;
    for (final o in item?.item.input.options ?? const <Option>[]) {
      if (o.id == answer.optionId && (o.text ?? '').isEmpty) return matchMediaUrl(item, o.mediaId);
    }
    return null;
  }
}
