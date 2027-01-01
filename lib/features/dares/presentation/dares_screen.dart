import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../games/presentation/game_look.dart';
import '../data/dares_repository.dart';
import '../domain/dare.dart';
import 'dare_widgets.dart';

/// The dares I sent and answered this week.
class DaresScreen extends ConsumerWidget {
  const DaresScreen({super.key});

  String _line(L10n l10n, Dare d) {
    final own = d.myAnswer;
    if (own != null) {
      return switch (own.outcome) {
        DareOutcome.beaten => l10n.dareWon(d.from.name),
        DareOutcome.kept => l10n.dareLost(d.from.name),
        DareOutcome.tied => l10n.dareTied,
      };
    }
    if (d.answers.isNotEmpty) return l10n.daresAnswered(d.answers.length);
    return d.over ? l10n.dareNobodyEver : l10n.dareNobodyYet;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final async = ref.watch(myDaresProvider);
    final dares = async.value;
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.daresTitle),
      body: dares == null || dares.isEmpty
          ? Center(
              child: switch (async) {
                AsyncError(:final error) when dares == null => EmptyState(
                  mood: MascotMood.sad,
                  title: describeError(context, error),
                  actionLabel: l10n.retry,
                  onAction: () => ref.invalidate(myDaresProvider),
                ),
                _ when dares == null => const Mascot(size: 120, mood: MascotMood.thinking),
                _ => EmptyState(title: l10n.daresNone, body: l10n.dareAskLine),
              },
            )
          : RefreshIndicator(
              onRefresh: () => ref.refresh(myDaresProvider.future),
              child: ListView.separated(
                padding: const EdgeInsets.all(LammaSpace.gutter),
                itemCount: dares.length,
                separatorBuilder: (_, _) => const SizedBox(height: LammaSpace.sm),
                itemBuilder: (context, i) {
                  final d = dares[i];
                  return GlowCard(
                    onTap: () => unawaited(context.push(Routes.dare(d.code))),
                    padding: const EdgeInsets.all(LammaSpace.md),
                    child: Row(
                      children: [
                        LammaEmoji(d.game?.emoji ?? dareEmoji, size: 36),
                        const SizedBox(width: LammaSpace.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                d.title(l10n),
                                style: LammaType.titleMd.copyWith(color: c.textPrimary),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                _line(l10n, d),
                                style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: LammaSpace.sm),
                        Text(
                          '${d.mine ? d.score : d.myAnswer?.score ?? d.score}',
                          style: LammaType.statLg.copyWith(color: c.textPrimary),
                          textDirection: TextDirection.ltr,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
    );
  }
}
