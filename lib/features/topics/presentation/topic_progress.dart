import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/bank.dart';

/// How much of a topic's pool the player has seen: the count and a bar. A finished topic
/// says so, with [onOtherTopics] as the way on.
class TopicProgressCard extends StatelessWidget {
  const TopicProgressCard({required this.bank, super.key, this.onOtherTopics});

  final BankState bank;
  final VoidCallback? onOtherTopics;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    if (bank.finished) {
      return GlowCard(
        padding: const EdgeInsets.all(LammaSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const LammaEmoji('🏁', size: LammaIconSize.xl),
                const SizedBox(width: LammaSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.topicFinishedTitle,
                        style: LammaType.titleMd.copyWith(color: c.textPrimary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.topicFinishedBody,
                        style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (onOtherTopics != null) ...[
              const SizedBox(height: LammaSpace.sm),
              LammaButton(
                label: l10n.otherTopics,
                kind: LammaButtonKind.secondary,
                size: LammaButtonSize.md,
                onPressed: onOtherTopics,
              ),
            ],
          ],
        ),
      );
    }
    return GlowCard(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.topicProgressTitle,
                  style: LammaType.labelLg.copyWith(color: c.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: LammaSpace.sm),
              Text(
                '${bank.seen} / ${bank.total}',
                textDirection: TextDirection.ltr,
                style: LammaType.statMd.copyWith(color: c.saffronText),
                semanticsLabel: l10n.topicSeen(bank.seen, bank.total),
              ),
            ],
          ),
          const SizedBox(height: LammaSpace.sm),
          LammaProgressBar(value: bank.fraction),
        ],
      ),
    );
  }
}

/// The one-line version for a list row: a thin bar over "seen of total", or the finished mark.
class TopicProgressLine extends StatelessWidget {
  const TopicProgressLine({required this.bank, super.key});

  final BankState bank;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final muted = LammaType.labelSm.copyWith(color: c.textMuted);
    if (bank.finished) {
      return Row(
        children: [
          Icon(LammaIcons.checkCircle, size: LammaIconSize.xs, color: c.correct),
          const SizedBox(width: LammaSpace.xs),
          Flexible(
            child: Text(
              l10n.topicFinishedMark,
              style: LammaType.labelSm.copyWith(color: c.textSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        LammaProgressBar(value: bank.fraction, height: 6),
        const SizedBox(height: LammaSpace.xs),
        Text(
          l10n.topicSeen(bank.seen, bank.total),
          style: muted,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
