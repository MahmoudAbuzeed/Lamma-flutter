import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../data/match_controller.dart';
import 'party_format.dart';
import 'party_parts.dart';

/// Who has answered the open question, and what, as far as this player may
/// see it yet. Each row listens for its own player only.
class PartyPlayersCard extends ConsumerWidget {
  const PartyPlayersCard({required this.matchId, super.key});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (ids, answered, total) = ref.watch(
      matchControllerProvider(matchId).select((s) {
        final seen = s.isTable
            ? {...s.answeredIds, if (s.myAnswer != null && s.me != null) s.me!}.length
            : s.answered;
        return (
          s.standings.map((p) => p.userId).join('\u0000'),
          seen,
          s.total > 0 ? s.total : s.standings.length,
        );
      }),
    );
    return PartyCard(
      title: context.l10n.playersTitle,
      trailing: CountChip('$answered/$total'),
      children: [
        for (final id in ids.split('\u0000'))
          if (id.isNotEmpty)
            PlayerAnswerRow(key: ValueKey('answer-$id'), matchId: matchId, userId: id),
      ],
    );
  }
}

/// One player while the question is open or its answers are closed: dots
/// until they send, then their answer and value when this player may see
/// them, or just that they answered.
class PlayerAnswerRow extends ConsumerWidget {
  const PlayerAnswerRow({required this.matchId, required this.userId, super.key});

  final String matchId;
  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final v = ref.watch(
      matchControllerProvider(matchId).select((s) {
        final p = s.standingOf(userId);
        final mine = userId == s.me;
        final peer = s.peerAnswers[userId];
        final text = mine && s.myAnswer != null
            ? describeAnswer(s.item, s.myAnswer!.toJson())
            : describeAnswer(s.item, peer?.payload);
        // The last question's stakes were shown to the table before it opened.
        final stake = s.isFinaleItem ? s.finale?.stakeOf(userId) : null;
        final value =
            stake ??
            (mine ? ((s.isFinaleItem ? s.finaleBet : s.pick) ?? peer?.wager) : peer?.wager);
        return (
          name: p?.name ?? '',
          avatar: p?.avatarUrl,
          host: userId == s.hostUserId,
          mine: mine,
          text: text,
          value: stake ?? (text == null && !s.answersClosed ? null : value),
          answered: text != null || s.answeredIds.contains(userId),
          away: s.away.contains(userId) || p?.connected == false,
          closed: s.answersClosed,
          leftApp: s.leftApp.contains(userId),
        );
      }),
    );
    final Widget line;
    if (v.text != null) {
      line = EmojiText(
        v.text!,
        style: LammaType.titleMd.copyWith(color: c.textPrimary),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    } else if (v.answered) {
      line = Row(
        children: [
          Icon(LammaIcons.checkCircle, size: LammaIconSize.sm, color: c.saffronText),
          const SizedBox(width: LammaSpace.xs),
          Flexible(
            child: Text(
              l10n.answerSent,
              style: LammaType.labelLg.copyWith(color: c.textSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    } else if (v.closed) {
      line = Text(l10n.noAnswer, style: LammaType.labelLg.copyWith(color: c.textMuted));
    } else if (v.away) {
      // Nobody is waiting for this player: dots would say they are thinking.
      line = Text(l10n.playerAway, style: LammaType.labelLg.copyWith(color: c.textMuted));
    } else {
      line = const Align(alignment: AlignmentDirectional.centerStart, child: ThinkingDots());
    }
    return RepaintBoundary(
      child: PartyRow(
        mine: v.mine,
        children: [
          PlayerFace(userId: userId, name: v.name, avatarUrl: v.avatar, host: v.host),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  v.name,
                  style: LammaType.labelMd.copyWith(color: c.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                line,
                if (v.leftApp) const LeftAppMark(),
              ],
            ),
          ),
          const SizedBox(width: LammaSpace.sm),
          ValueBadge(value: v.value),
        ],
      ),
    );
  }
}
