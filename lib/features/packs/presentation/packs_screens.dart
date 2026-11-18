import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../discover/data/discover_repository.dart';
import '../../play/data/play_difficulty_controller.dart';
import '../data/packs_repository.dart';

/// "Surprise me": ask for a new pack (optionally themed by category) and
/// browse earlier ones. Entry points hide unless `ai_packs` is on.
class PacksScreen extends ConsumerStatefulWidget {
  const PacksScreen({super.key});

  @override
  ConsumerState<PacksScreen> createState() => _PacksScreenState();
}

class _PacksScreenState extends ConsumerState<PacksScreen> {
  String? _categoryId;
  bool _requesting = false;

  Future<void> _request() async {
    setState(() => _requesting = true);
    ref.read(hapticsProvider).tap();
    try {
      final pack = await ref
          .read(packsRepositoryProvider)
          .request(
            lang: ref.read(localeControllerProvider).wire,
            categoryId: _categoryId,
            difficulty: ref.read(playDifficultyControllerProvider).level?.wire,
          );
      ref.invalidate(myPacksProvider);
      if (mounted) await context.push(Routes.pack(pack.id));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final packs = ref.watch(myPacksProvider);
    return LammaScaffold(
      accent: c.lilac,
      appBar: LammaAppBar(title: l10n.packs),
      body: RefreshIndicator(
        color: c.saffron,
        backgroundColor: c.surface,
        onRefresh: () async {
          ref.invalidate(myPacksProvider);
          await ref.read(myPacksProvider.future);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, 32),
          children: [
            GlowCard(
              glow: GlowLevel.hero,
              accent: c.lilac,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Mascot(size: 64, mood: MascotMood.happy),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.packsSubtitle,
                          style: LammaType.titleLg.copyWith(color: c.textPrimary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final cat in categories)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: ChoiceChip(
                              label: Text('${cat.icon ?? ''} ${cat.localized(arabic)}'),
                              selected: _categoryId == cat.id,
                              onSelected: (v) => setState(() => _categoryId = v ? cat.id : null),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  LammaButton(
                    label: l10n.newPack,
                    icon: const Text('✨'),
                    loading: _requesting,
                    onPressed: _requesting ? null : _request,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ...packs.when(
              loading: () => [const Center(child: CircularProgressIndicator())],
              error: (e, _) => [Text(describeError(context, e))],
              data: (page) => [
                for (final (i, p) in page.items.indexed)
                  StaggerIn(
                    index: i,
                    child: _PackRow(pack: p),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PackRow extends StatelessWidget {
  const _PackRow({required this.pack});

  final AiPack pack;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final (emoji, color) = switch (pack.status) {
      PackStatus.ready => ('🎁', c.correct),
      PackStatus.pending => ('⏳', c.saffron),
      PackStatus.failed => ('😕', c.wrong),
      PackStatus.expired => ('📦', c.textMuted),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlowCard(
        onTap: () => context.push(Routes.pack(pack.id)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 26)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pack.title.isEmpty ? l10n.packs : pack.title,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  ),
                  if (pack.total > 0)
                    Text(
                      l10n.packProgress(pack.played, pack.total),
                      style: LammaType.labelSm.copyWith(color: color),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}

/// One pack: waits while PENDING, then lists its quizzes. Playing an item
/// sends `context: PACK` with the pack id.
class PackScreen extends ConsumerWidget {
  const PackScreen({required this.packId, super.key});

  final String packId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final pack = ref.watch(packProvider(packId));
    return LammaScaffold(
      accent: c.lilac,
      appBar: const LammaAppBar(),
      body: switch (pack) {
        AsyncData(:final value) => _PackBody(pack: value),
        AsyncError(:final error) when !pack.isLoading => Center(
          child: Text(describeError(context, error)),
        ),
        _ when pack.value != null => _PackBody(pack: pack.value!),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _PackBody extends ConsumerWidget {
  const _PackBody({required this.pack});

  final AiPack pack;

  Future<void> _react(
    BuildContext context,
    WidgetRef ref,
    String reaction, {
    String? quizId,
    String? reason,
  }) async {
    ref.read(hapticsProvider).tap();
    try {
      await ref
          .read(packsRepositoryProvider)
          .feedback(pack.id, reaction: reaction, quizId: quizId, reason: reason);
      ref.invalidate(packProvider(pack.id));
      if (context.mounted) showToast(context, context.l10n.feedbackThanks);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _thumbsDown(BuildContext context, WidgetRef ref, PackItem item) async {
    final l10n = context.l10n;
    final reason = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (r, label) in [
              ('wrong_answer', l10n.reasonWrongAnswer),
              ('offensive', l10n.reasonOffensive),
              ('boring', l10n.reasonBoring),
              ('other', l10n.reasonOther),
            ])
              ListTile(title: Text(label), onTap: () => Navigator.pop(ctx, r)),
          ],
        ),
      ),
    );
    if (reason == null || !context.mounted) return;
    await _react(context, ref, 'down', quizId: item.quiz.id, reason: reason);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    if (pack.status == PackStatus.pending) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Mascot(size: 130, mood: MascotMood.thinking),
            const SizedBox(height: 16),
            Text(l10n.packBuilding, style: LammaType.titleLg.copyWith(color: c.textPrimary)),
          ],
        ),
      );
    }
    if (pack.status != PackStatus.ready) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(LammaSpace.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Mascot(size: 110, mood: MascotMood.sad),
              const SizedBox(height: 12),
              Text(
                pack.status == PackStatus.expired ? l10n.packExpired : l10n.packFailed,
                style: LammaType.titleLg.copyWith(color: c.textPrimary),
                textAlign: TextAlign.center,
              ),
              if (pack.failReason != null)
                Text(
                  pack.failReason!,
                  textAlign: TextAlign.center,
                  style: LammaType.bodySm.copyWith(color: c.textMuted),
                ),
            ],
          ),
        ),
      );
    }
    final category = pack.theme['category'] as Map<String, dynamic>?;
    final sub = pack.theme['subcategory'] as Map<String, dynamic>?;
    String? name(Map<String, dynamic>? m) =>
        m == null ? null : (arabic ? m['nameAr'] : m['nameEn'])?.toString();
    final themeText = [name(category), name(sub)].whereType<String>().join(' › ');
    return ListView(
      padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, 32),
      children: [
        PopIn(
          child: Text(pack.title, style: LammaType.displayMd.copyWith(color: c.textPrimary)),
        ),
        if (themeText.isNotEmpty)
          Text(
            '${category?['icon'] ?? '🗂️'} $themeText',
            style: LammaType.labelLg.copyWith(color: c.saffronText),
          ),
        if (pack.description.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(pack.description, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
        ],
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(LammaRadius.pill),
          child: LinearProgressIndicator(
            value: pack.total == 0 ? 0 : pack.played / pack.total,
            minHeight: 8,
            backgroundColor: c.surfaceRaised,
            color: c.correct,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.packProgress(pack.played, pack.total),
          style: LammaType.labelSm.copyWith(color: c.textMuted),
        ),
        const SizedBox(height: 16),
        for (final (i, item) in pack.items.indexed)
          StaggerIn(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      QuizCardTile(
                        card: item.quiz,
                        horizontal: true,
                        onTap: () => context.push(
                          Routes.quiz(item.quiz.id, context: 'PACK', packId: pack.id),
                        ),
                      ),
                      if (item.played)
                        PositionedDirectional(
                          top: 8,
                          end: 10,
                          child: Text('✅', style: LammaType.titleMd),
                        ),
                    ],
                  ),
                  if (item.isAiWritten)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8, top: 4),
                      child: Row(
                        children: [
                          Text(
                            '🤖 ${l10n.writtenByAi}',
                            style: LammaType.labelSm.copyWith(color: c.lilac),
                          ),
                          const Spacer(),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              item.reaction == 'up'
                                  ? Icons.thumb_up_rounded
                                  : Icons.thumb_up_outlined,
                              size: 18,
                            ),
                            onPressed: () => _react(context, ref, 'up', quizId: item.quiz.id),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              item.reaction == 'down'
                                  ? Icons.thumb_down_rounded
                                  : Icons.thumb_down_outlined,
                              size: 18,
                            ),
                            onPressed: () => _thumbsDown(context, ref, item),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.filledTonal(
              iconSize: 28,
              icon: Icon(pack.reaction == 'up' ? Icons.thumb_up_rounded : Icons.thumb_up_outlined),
              onPressed: () => _react(context, ref, 'up'),
            ),
            const SizedBox(width: 16),
            IconButton.filledTonal(
              iconSize: 28,
              icon: Icon(
                pack.reaction == 'down' ? Icons.thumb_down_rounded : Icons.thumb_down_outlined,
              ),
              onPressed: () => _react(context, ref, 'down'),
            ),
          ],
        ),
      ],
    );
  }
}
