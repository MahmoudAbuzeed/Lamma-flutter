import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/media/media_url.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/lamma_emoji.dart';
import '../../quiz/domain/quiz_document.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import '../inputs/discrete_inputs.dart';

/// Shared selectors for renderers.
extension PlaySelectors on WidgetRef {
  ItemAnswer? answerOf(PlayArgs args, String itemId) =>
      watch(playSessionProvider(args).select((s) => s.answers[itemId]));

  String? mediaUrl(PlayArgs args, String? mediaId, {bool audio = false}) {
    final detail = read(playSessionProvider(args)).detail;
    final p = detail?.preloadFor(mediaId);
    return resolveMediaUrl(audio ? p?.audioUrl : p?.imageUrl());
  }

  /// The credit to show with a picture, when its licence asks for one.
  String? mediaCredit(PlayArgs args, String? mediaId) =>
      read(playSessionProvider(args)).detail?.preloadFor(mediaId)?.attribution;
}

PickState pickStateOf(ItemAnswer? a) {
  if (a == null) return PickState.none;
  return switch (a.correct) {
    true => PickState.correct,
    false => PickState.wrong,
    null => PickState.pending,
  };
}

/// The current prompt banner used by board formats (picture click, map).
class PromptBanner extends StatelessWidget {
  const PromptBanner({required this.item, required this.index, required this.total, super.key});

  final QuizItem? item;
  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.fromLTRB(LammaSpace.gutter, 4, LammaSpace.gutter, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: ShapeDecoration(
        color: c.surfaceRaised,
        shape: LammaShape.squircle(
          LammaRadius.md,
          side: BorderSide(color: c.saffron.withValues(alpha: 0.5)),
        ),
      ),
      child: Row(
        children: [
          const LammaEmoji('👆', size: 22),
          const SizedBox(width: LammaSpace.sm),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Text(
                item?.prompt.text ?? '',
                key: ValueKey(item?.id),
                style: LammaType.titleMd.copyWith(color: c.textPrimary),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          Text(
            '${index + 1}/$total',
            style: LammaType.labelMd.copyWith(color: c.textMuted),
            textDirection: TextDirection.ltr,
          ),
        ],
      ),
    );
  }
}

/// Asks before a format that hands in the whole quiz with one button (ORDER_UP, SORTABLE):
/// there is no second try.
Future<bool> confirmLockIn(BuildContext context) async {
  final l10n = context.l10n;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.lockInTitle),
      content: Text(l10n.lockInBody),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.lockInKeep)),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.confirmAnswer)),
      ],
    ),
  );
  return ok == true;
}
