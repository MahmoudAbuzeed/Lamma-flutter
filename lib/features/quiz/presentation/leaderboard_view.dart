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
    final board = ref.watch(
      leaderboardProvider(quizId: widget.quizId, modeId: widget.modeId, scope: _scope),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 10, LammaSpace.gutter, 4),
          child: SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'global', label: Text('🌍 ${context.l10n.scopeWorld}')),
              ButtonSegment(value: 'country', label: Text('📍 ${context.l10n.country}')),
            ],
            selected: {_scope},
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
                      const SizedBox(height: 12),
                      for (final (i, e) in b.entries.indexed)
                        StaggerIn(
                          index: i,
                          child: _Row(entry: e, me: b.me?.rank == e.rank),
                        ),
                      if (b.me != null &&
                          b.me!.rank != null &&
                          !b.entries.any((e) => e.rank == b.me!.rank)) ...[
                        const SizedBox(height: 8),
                        _Row(
                          entry: LeaderboardEntry(
                            rank: b.me!.rank!,
                            userId: 'me',
                            name: '…',
                            bestScore: b.me!.bestScore,
                            bestTimeMs: b.me!.bestTimeMs,
                          ),
                          me: true,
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

class MiniPodium extends StatelessWidget {
  const MiniPodium({required this.top, super.key});

  final List<LeaderboardEntry> top;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget column(LeaderboardEntry e, double height, Color color, String crown, int delay) {
      return Expanded(
        child: PopIn(
          delay: Duration(milliseconds: delay),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(crown, style: const TextStyle(fontSize: 20)),
              CircleAvatar(
                radius: 20,
                backgroundColor: c.surfaceRaised,
                child: Text(
                  e.name.isEmpty ? '?' : e.name.characters.first,
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                e.name,
                style: LammaType.labelMd.copyWith(color: c.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text('${e.bestScore}', style: LammaType.labelSm.copyWith(color: c.textSecondary)),
              const SizedBox(height: 4),
              Container(
                height: height,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [color, color.withValues(alpha: 0.4)],
                  ),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                ),
                alignment: Alignment.center,
                child: Text('${e.rank}', style: LammaType.displaySm.copyWith(color: c.onSaffron)),
              ),
            ],
          ),
        ),
      );
    }

    const tiers = LammaColors.tiers;
    return SizedBox(
      height: 190,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          column(top[1], 54, tiers[LeagueTier.silver]!.base, '🥈', 250),
          const SizedBox(width: 8),
          column(top[0], 78, tiers[LeagueTier.gold]!.base, '👑', 500),
          const SizedBox(width: 8),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GlowCard(
        glow: me ? GlowLevel.soft : GlowLevel.none,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        border: true,
        color: me ? c.saffron.withValues(alpha: 0.12) : null,
        child: Row(
          children: [
            SizedBox(
              width: 32,
              child: Text(
                '${entry.rank}',
                style: LammaType.titleLg.copyWith(color: me ? c.saffronText : c.textSecondary),
              ),
            ),
            CircleAvatar(
              radius: 16,
              backgroundColor: c.surfaceRaised,
              child: Text(
                entry.name.isEmpty ? '?' : entry.name.characters.first,
                style: LammaType.labelLg.copyWith(color: c.textPrimary),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                entry.name,
                style: LammaType.titleMd.copyWith(color: c.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (entry.country != null)
              Text(_flag(entry.country!), style: const TextStyle(fontSize: 14)),
            const SizedBox(width: 8),
            Text('${entry.bestScore}', style: LammaType.displaySm.copyWith(color: c.textPrimary)),
          ],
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
