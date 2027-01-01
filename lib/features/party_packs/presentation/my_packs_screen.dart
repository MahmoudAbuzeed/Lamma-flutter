import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../occasions/data/occasions_repository.dart';
import '../../occasions/presentation/occasion_look.dart';
import '../../occasions/presentation/occasion_screen.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../quiz/presentation/format_label.dart';
import '../../quiz/presentation/play_alone.dart';
import '../../studio/data/studio_repository.dart';
import '../../studio/presentation/studio_tab.dart' show quizStatusStyle;
import '../data/party_packs.dart';

/// «باكدجاتي»: the packs I made for my parties, to edit, host, share or delete.
class MyPacksScreen extends ConsumerWidget {
  const MyPacksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final packs = ref.watch(myPacksProvider);
    final kitOn = ref.watch(flagProvider(FlagKeys.occasionKit));
    Widget entry(List<QuizCard> mine) => OccasionEntry(
      packs: [
        for (final p in mine)
          if (p.canBeDressed) (id: p.id, title: p.title),
      ],
    );
    return LammaScaffold(
      accent: c.coral,
      appBar: LammaAppBar(title: l10n.myPacks),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(myDraftsProvider.future),
        child: switch (packs) {
          AsyncData(:final value) when value.isEmpty => ListView(
            padding: const EdgeInsets.all(LammaSpace.gutter),
            children: [
              if (kitOn) entry(value),
              EmptyState(
                title: l10n.noPacksYet,
                body: l10n.makePackBody,
                actionLabel: l10n.makePack,
                actionIcon: LammaIcons.add,
                onAction: () => context.push(Routes.packNew),
              ),
            ],
          ),
          AsyncData(:final value) => ListView.separated(
            padding: const EdgeInsets.all(LammaSpace.gutter),
            itemCount: value.length + (kitOn ? 1 : 0),
            separatorBuilder: (_, _) => const SizedBox(height: LammaSpace.sm),
            itemBuilder: (context, i) =>
                kitOn && i == 0 ? entry(value) : PackRow(card: value[i - (kitOn ? 1 : 0)]),
          ),
          AsyncError(:final error) => ListView(
            children: [EmptyState(title: describeError(context, error))],
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
      bottom: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            LammaSpace.sm,
            LammaSpace.gutter,
            LammaSpace.sm,
          ),
          child: LammaButton(
            label: l10n.newQuestionPack,
            icon: const Icon(LammaIcons.add),
            onPressed: () => context.push(Routes.packNew),
          ),
        ),
      ),
    );
  }
}

/// One of my packs: its name, how many questions, who can see it, and a menu.
/// [onPick] makes the row choose the pack (the party picker); without it a
/// tap opens the editor.
class PackRow extends ConsumerWidget {
  const PackRow({required this.card, super.key, this.onPick});

  final QuizCard card;
  final ValueChanged<QuizCard>? onPick;

  Future<void> _menu(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final kitOn = ref.read(flagProvider(FlagKeys.occasionKit));
    final dressed = ref.read(occasionKitsProvider).value?.of(card.id) != null;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LammaListRow(
              icon: LammaIcons.edit,
              title: l10n.editPack,
              onTap: () => Navigator.pop(sheet, 'edit'),
            ),
            if (card.published)
              LammaListRow(
                icon: LammaIcons.confetti,
                title: l10n.hostWithPack,
                onTap: () => Navigator.pop(sheet, 'host'),
              ),
            if (card.published)
              LammaListRow(
                icon: LammaIcons.play,
                title: l10n.playSolo,
                subtitle: l10n.playAloneBody,
                onTap: () => Navigator.pop(sheet, 'alone'),
              ),
            if (kitOn && card.canBeDressed)
              LammaListRow(
                key: const ValueKey('pack-occasion'),
                icon: LammaIcons.gift,
                title: l10n.occasionKit,
                subtitle: l10n.occasionEntryLine,
                onTap: () => Navigator.pop(sheet, 'occasion'),
              ),
            // A pack dressed for somebody's day is theirs, and never goes public.
            if (card.isPrivate && !dressed)
              LammaListRow(
                icon: LammaIcons.globe,
                title: l10n.makePublic,
                subtitle: l10n.makePublicBody,
                onTap: () => Navigator.pop(sheet, 'public'),
              ),
            LammaListRow(
              icon: LammaIcons.delete,
              title: l10n.deletePack,
              danger: true,
              onTap: () => Navigator.pop(sheet, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    final repo = ref.read(studioRepositoryProvider);
    switch (choice) {
      case 'edit':
        unawaited(context.push(Routes.partyPack(card.id)));
      case 'host':
        unawaited(context.push(Routes.hostParty(quizId: card.id)));
      case 'alone':
        playPackAlone(context, ref, card.id);
      case 'occasion':
        unawaited(context.push(Routes.occasion(card.id)));
      case 'public':
        if (!await _confirm(context, l10n.makePublic, l10n.makePublicBody, l10n.makePublic)) {
          return;
        }
        try {
          await repo.setVisibility(card.id, 'public');
          ref.invalidate(myDraftsProvider);
        } catch (e) {
          if (context.mounted) showError(context, e);
        }
      case 'delete':
        if (!context.mounted) return;
        final ok = await _confirm(
          context,
          l10n.deletePack,
          l10n.deletePackConfirm(card.title),
          l10n.deletePack,
        );
        if (!ok) return;
        try {
          await repo.delete(card.id);
          ref.invalidate(myDraftsProvider);
        } catch (e) {
          if (context.mounted) showError(context, e);
        }
    }
  }

  static Future<bool> _confirm(
    BuildContext context,
    String title,
    String body,
    String action,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.l10n.cancel)),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final (tone, statusLabel) = quizStatusStyle(context, card.status ?? 'DRAFT');
    final occasion = ref.watch(occasionKitsProvider).value?.of(card.id);
    final pick = onPick;
    return GlowCard(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(LammaRadius.md),
        onTap: pick != null ? () => pick(card) : () => context.push(Routes.partyPack(card.id)),
        child: Row(
          children: [
            LammaEmoji(occasion?.occasion.emoji ?? '📝', size: 36),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      l10n.items(card.itemCount),
                      statusLabel,
                      if (card.published) card.playedLabel(l10n),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LammaType.labelMd.copyWith(color: tone),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: l10n.moreOptions,
              onPressed: () => _menu(context, ref),
              icon: Icon(LammaIcons.more, color: c.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
