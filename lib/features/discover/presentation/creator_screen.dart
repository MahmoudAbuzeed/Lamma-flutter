import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../community/data/community_repository.dart';
import '../../community/presentation/community_widgets.dart';
import '../data/discover_repository.dart';
import '../domain/discover.dart';

/// `GET /creators/:username`: who made it, their totals and their quizzes.
class CreatorScreen extends ConsumerWidget {
  const CreatorScreen({required this.username, super.key});

  final String username;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(creatorPageProvider(username));
    return LammaScaffold(
      accent: context.colors.lilac,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        actions: [
          if (page.value != null)
            IconButton(
              tooltip: context.l10n.report,
              icon: const Icon(Icons.flag_outlined),
              onPressed: () =>
                  showReportSheet(context, target: ReportTarget.user, targetId: page.value!.id),
            ),
        ],
      ),
      body: page.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(describeError(context, e))),
        data: (p) => _Body(page: p),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.page});

  final CreatorPage page;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final totals = page.totals ?? const {};
    int total(String key) => (totals[key] as num?)?.toInt() ?? 0;
    return ListView(
      padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, 32),
      children: [
        PopIn(
          child: Center(
            child: CircleAvatar(
              radius: 44,
              backgroundColor: c.surfaceRaised,
              foregroundImage: page.avatarUrl == null
                  ? null
                  : CachedNetworkImageProvider(page.avatarUrl!),
              child: Text(
                page.name.isEmpty ? '?' : page.name.characters.first,
                style: LammaType.displayLg.copyWith(color: c.textPrimary),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          page.name,
          textAlign: TextAlign.center,
          style: LammaType.displayMd.copyWith(color: c.textPrimary),
        ),
        if (page.username != null)
          Text(
            '@${page.username}',
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: LammaType.labelLg.copyWith(color: c.textMuted),
          ),
        if (page.bio != null && page.bio!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            page.bio!,
            textAlign: TextAlign.center,
            style: LammaType.bodyMd.copyWith(color: c.textSecondary),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            _Total(emoji: '🧩', label: l10n.creatorQuizzes, value: total('quizzes')),
            const SizedBox(width: 8),
            _Total(emoji: '▶️', label: l10n.totalPlays, value: total('plays')),
            const SizedBox(width: 8),
            _Total(emoji: '❤️', label: l10n.favorites, value: total('favorites')),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          '🧩 ${l10n.creatorQuizzes}',
          style: LammaType.displaySm.copyWith(color: c.textPrimary),
        ),
        const SizedBox(height: 8),
        if (page.quizzes.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: Mascot(size: 90, mood: MascotMood.sleepy)),
          ),
        for (final (i, q) in page.quizzes.indexed)
          StaggerIn(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: QuizCardTile(card: q, horizontal: true),
            ),
          ),
      ],
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.emoji, required this.label, required this.value});

  final String emoji;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: GlowCard(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        child: Column(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 18)),
            CountUp(
              value: value,
              style: LammaType.displaySm.copyWith(color: c.textPrimary),
            ),
            Text(
              label,
              style: LammaType.labelSm.copyWith(color: c.textSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
