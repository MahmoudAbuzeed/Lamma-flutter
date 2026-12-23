import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/head_to_head_repository.dart';
import '../domain/head_to_head.dart';

/// Everyone I have a score with, the latest opponent first. A row opens the
/// record with that player.
class HeadToHeadListScreen extends ConsumerWidget {
  const HeadToHeadListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final list = ref.watch(headToHeadListProvider);
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.h2hTitle),
      body: list.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(describeError(context, e))),
        data: (pairs) => RefreshIndicator(
          onRefresh: () => ref.refresh(headToHeadListProvider.future),
          child: pairs.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    const SizedBox(height: LammaSpace.xxl),
                    EmptyState(title: l10n.h2hEmptyTitle, body: l10n.h2hEmptyBody),
                  ],
                )
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(LammaSpace.gutter),
                  children: [
                    for (final (i, pair) in pairs.indexed)
                      StaggerIn(
                        index: i,
                        child: _PairRow(
                          pair: pair,
                          onTap: () => context.push(Routes.headToHeadWith(pair.user.id)),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _PairRow extends StatelessWidget {
  const _PairRow({required this.pair, required this.onTap});

  final HeadToHead pair;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final r = pair.record;
    final number = LammaType.statLg.copyWith(color: c.textPrimary);
    final (under, ink) = pair.asksMe
        ? (l10n.h2hAsksReset, c.saffronText)
        : pair.waitsForThem
        ? (l10n.h2hWaitingShort, c.textSecondary)
        : (l10n.h2hPlayed(r.played), c.textSecondary);
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.sm),
      child: GlowCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
        child: Row(
          children: [
            UserAvatar(name: pair.user.name, imageUrl: pair.user.avatarUrl),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pair.user.name,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    under,
                    style: LammaType.labelMd.copyWith(color: ink),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            // Mine first, as on the record itself.
            Text('${r.wins}', style: number),
            Text(' : ', style: number.copyWith(color: c.textMuted)),
            Text('${r.losses}', style: number),
            const SizedBox(width: LammaSpace.xs),
            Icon(LammaIcons.chevronEnd, size: LammaIconSize.sm, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}
