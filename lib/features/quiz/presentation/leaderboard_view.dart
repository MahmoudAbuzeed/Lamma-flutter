import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/quiz_repository.dart';
import '../domain/leaderboard.dart';

/// Global / country leaderboard of one (quiz, mode) with a mini podium.
class LeaderboardView extends ConsumerStatefulWidget {
  const LeaderboardView({required this.quizId, required this.modeId, super.key});

  final String quizId;
  final String modeId;

  @override
  ConsumerState<LeaderboardView> createState() => _LeaderboardViewState();
}

class _LeaderboardViewState extends ConsumerState<LeaderboardView> {
  String _scope = 'global';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final board = ref.watch(
      leaderboardProvider(quizId: widget.quizId, modeId: widget.modeId, scope: _scope),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            LammaSpace.md,
            LammaSpace.gutter,
            LammaSpace.xs,
          ),
          child: SegmentedButton<String>(
            segments: [
              ButtonSegment(
                value: 'global',
                label: _ScopeLabel(emoji: '🌍', text: context.l10n.scopeWorld),
              ),
              ButtonSegment(
                value: 'country',
                label: _ScopeLabel(emoji: '📍', text: context.l10n.country),
              ),
            ],
            selected: {_scope},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _scope = s.first),
          ),
        ),
        Expanded(
          child: board.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text(describeError(context, e))),
            data: (b) => b.entries.isEmpty
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(LammaSpace.gutter),
                    child: Column(
                      children: [
                        EmptyState(
                          mood: MascotMood.thinking,
                          mascotSize: 90,
                          title: context.l10n.noData,
                        ),
                        SignInBanner(body: context.l10n.guestNudge),
                      ],
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(LammaSpace.gutter),
                    children: [
                      if (b.entries.length >= 3) MiniPodium(top: b.entries.take(3).toList()),
                      const SizedBox(height: LammaSpace.md),
                      GlowCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            for (final (i, e) in b.entries.indexed)
                              StaggerIn(
                                index: i,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (i > 0)
                                      Divider(
                                        height: 1,
                                        thickness: 1,
                                        color: c.hairline,
                                        indent: LammaSpace.lg,
                                        endIndent: LammaSpace.lg,
                                      ),
                                    _Row(entry: e, me: b.me?.rank == e.rank),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (b.me != null &&
                          b.me!.rank != null &&
                          !b.entries.any((e) => e.rank == b.me!.rank)) ...[
                        const SizedBox(height: LammaSpace.sm),
                        GlowCard(
                          padding: EdgeInsets.zero,
                          child: _Row(
                            entry: LeaderboardEntry(
                              rank: b.me!.rank!,
                              userId: 'me',
                              name: '…',
                              bestScore: b.me!.bestScore,
                              bestTimeMs: b.me!.bestTimeMs,
                            ),
                            me: true,
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

/// A segment's label: its picture, then the word.
class _ScopeLabel extends StatelessWidget {
  const _ScopeLabel({required this.emoji, required this.text});

  final String emoji;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LammaEmoji(emoji, size: LammaIconSize.md),
        const SizedBox(width: LammaSpace.xs),
        Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

class MiniPodium extends StatelessWidget {
  const MiniPodium({required this.top, super.key});

  final List<LeaderboardEntry> top;

  static const double _medal = 28;
  static const double _avatar = 40;
  static const double _tallest = 78;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget column(LeaderboardEntry e, double height, Color color, String medal, int delay) {
      return Expanded(
        child: PopIn(
          delay: Duration(milliseconds: delay),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              LammaEmoji(medal, size: _medal),
              const SizedBox(height: 2),
              UserAvatar(name: e.name, imageUrl: e.avatarUrl, size: _avatar),
              const SizedBox(height: LammaSpace.xs),
              Text(
                e.name,
                style: LammaType.labelMd.copyWith(color: c.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                '${e.bestScore}',
                textDirection: TextDirection.ltr,
                style: LammaType.statSm.copyWith(color: c.textSecondary),
              ),
              const SizedBox(height: LammaSpace.xs),
              Container(
                height: height,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(LammaRadius.sm)),
                ),
                alignment: Alignment.center,
                // The tier colours are the same in both themes, so the numeral on them is too.
                child: Text(
                  '${e.rank}',
                  textDirection: TextDirection.ltr,
                  style: LammaType.statLg.copyWith(color: LammaPanes.ink),
                ),
              ),
            ],
          ),
        ),
      );
    }

    const tiers = LammaColors.tiers;
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle style) => scaler.scale(style.fontSize!) * style.height!;
    return SizedBox(
      // Room for the gold column at the current text size.
      height:
          _medal +
          2 +
          _avatar +
          2 * LammaSpace.xs +
          line(LammaType.labelMd) +
          line(LammaType.statSm) +
          _tallest +
          2,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          column(top[1], 54, tiers[LeagueTier.silver]!.base, '🥈', 250),
          const SizedBox(width: LammaSpace.sm),
          column(top[0], _tallest, tiers[LeagueTier.gold]!.base, '👑', 500),
          const SizedBox(width: LammaSpace.sm),
          column(top[2], 40, tiers[LeagueTier.bronze]!.base, '🥉', 0),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.entry, required this.me});

  final LeaderboardEntry entry;
  final bool me;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final medal = switch (entry.rank) {
      1 => '🥇',
      2 => '🥈',
      3 => '🥉',
      _ => null,
    };
    final flag = entry.country == null ? '' : _flag(entry.country!);
    // The player's own row is lit by an inset tile, concentric with the card around it.
    return Padding(
      padding: const EdgeInsets.all(LammaSpace.xs),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: me ? c.saffron.withValues(alpha: 0.12) : null,
          shape: LammaShape.squircle(LammaRadius.inner(LammaRadius.lg, LammaSpace.xs)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
          child: Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 32),
                child: medal != null
                    ? Align(
                        alignment: AlignmentDirectional.centerStart,
                        widthFactor: 1,
                        child: LammaEmoji(medal, size: LammaIconSize.lg),
                      )
                    : Text(
                        '${entry.rank}',
                        textDirection: TextDirection.ltr,
                        style: LammaType.statMd.copyWith(
                          color: me ? c.saffronText : c.textSecondary,
                        ),
                      ),
              ),
              UserAvatar(name: entry.name, imageUrl: entry.avatarUrl, size: 32),
              const SizedBox(width: LammaSpace.md),
              Expanded(
                child: Text(
                  entry.name,
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (flag.isNotEmpty) LammaEmoji(flag, size: LammaIconSize.md),
              const SizedBox(width: LammaSpace.sm),
              Text(
                '${entry.bestScore}',
                textDirection: TextDirection.ltr,
                style: LammaType.statLg.copyWith(color: me ? c.saffronText : c.textPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _flag(String cc) {
    if (cc.length != 2) return '';
    final u = cc.toUpperCase();
    return String.fromCharCodes([0x1F1E6 + u.codeUnitAt(0) - 65, 0x1F1E6 + u.codeUnitAt(1) - 65]);
  }
}
