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
import '../../discover/domain/discover.dart';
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
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            0,
            LammaSpace.gutter,
            LammaSpace.xxl,
          ),
          children: [
            _SurpriseHero(
              categories: categories,
              arabic: arabic,
              selectedId: _categoryId,
              requesting: _requesting,
              onPick: (id) => setState(() => _categoryId = id),
              onRequest: _request,
            ),
            const SizedBox(height: LammaSpace.xl),
            ...packs.when(
              loading: () => [const Center(child: CircularProgressIndicator())],
              error: (e, _) => [
                Text(
                  describeError(context, e),
                  style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ],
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

const PaneHue _hue = PaneHue.amethyst;
const double _heroPad = LammaSpace.lg + LammaSpace.xs;

/// The screen's lit pane: what a pack is, an optional theme for it, and the way to ask.
class _SurpriseHero extends StatelessWidget {
  const _SurpriseHero({
    required this.categories,
    required this.arabic,
    required this.selectedId,
    required this.requesting,
    required this.onPick,
    required this.onRequest,
  });

  final List<Category> categories;
  final bool arabic;
  final String? selectedId;
  final bool requesting;
  final ValueChanged<String?> onPick;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pane = LammaPanes.of(_hue);
    return GlassPane(
      hue: _hue,
      hero: true,
      radius: LammaRadius.xl,
      // Zero so the theme rail scrolls out to the pane's edge.
      padding: EdgeInsets.zero,
      glowAt: const AlignmentDirectional(0.78, -0.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(_heroPad, _heroPad, _heroPad, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.packsSubtitle,
                    style: LammaType.displaySm.copyWith(color: pane.on),
                  ),
                ),
                const SizedBox(width: LammaSpace.md),
                const LammaEmoji('🎁', size: 72),
              ],
            ),
          ),
          if (categories.isNotEmpty) ...[
            const SizedBox(height: LammaSpace.md),
            SizedBox(
              height: _ThemeChip.height(MediaQuery.textScalerOf(context)),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: _heroPad),
                itemCount: categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.sm),
                itemBuilder: (context, i) {
                  final cat = categories[i];
                  final selected = selectedId == cat.id;
                  return _ThemeChip(
                    emoji: cat.icon,
                    label: cat.localized(arabic),
                    selected: selected,
                    onTap: () => onPick(selected ? null : cat.id),
                  );
                },
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(_heroPad, LammaSpace.lg, _heroPad, _heroPad),
            child: LammaButton(
              label: l10n.newPack,
              kind: LammaButtonKind.accent,
              icon: const Icon(LammaIcons.sparkle),
              loading: requesting,
              onPressed: requesting ? null : onRequest,
            ),
          ),
        ],
      ),
    );
  }
}

/// A category to theme the pack by, drawn for the glass it sits on.
class _ThemeChip extends StatelessWidget {
  const _ThemeChip({required this.label, required this.selected, required this.onTap, this.emoji});

  final String label;
  final String? emoji;
  final bool selected;
  final VoidCallback onTap;

  static double height(TextScaler scaler) =>
      scaler.scale(LammaType.labelLg.fontSize!) * LammaType.labelLg.height! + 2 * LammaSpace.sm;

  @override
  Widget build(BuildContext context) {
    final pane = LammaPanes.of(_hue);
    final emoji = this.emoji;
    final hasArt = emoji != null && emoji.isNotEmpty;
    return Semantics(
      selected: selected,
      child: Squishy(
        onTap: onTap,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: selected ? pane.on : pane.onFaint,
            shape: const StadiumBorder(),
          ),
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              start: hasArt ? LammaSpace.sm + 2 : LammaSpace.md,
              end: LammaSpace.md,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasArt) ...[
                  LammaEmoji(emoji, size: LammaIconSize.md),
                  const SizedBox(width: LammaSpace.xs + 2),
                ],
                Text(
                  label,
                  style: LammaType.labelLg.copyWith(color: selected ? pane.bottom : pane.on),
                ),
              ],
            ),
          ),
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
    final (emoji, color, status) = switch (pack.status) {
      PackStatus.ready => ('🎁', pack.played >= pack.total ? c.correct : c.saffron, null),
      PackStatus.pending => ('⏳', c.saffronText, l10n.packBuilding),
      PackStatus.failed => ('😕', c.wrong, l10n.packFailed),
      PackStatus.expired => ('📦', c.textMuted, l10n.packExpired),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.md),
      child: GlowCard(
        onTap: () => context.push(Routes.pack(pack.id)),
        padding: const EdgeInsets.all(LammaSpace.md),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: c.surfaceGlass,
                shape: LammaShape.squircle(LammaRadius.inner(LammaRadius.lg, LammaSpace.md)),
              ),
              child: LammaEmoji(emoji, size: 28),
            ),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  EmojiText(
                    pack.title.isEmpty ? l10n.packs : pack.title,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (status != null)
                    Text(
                      status,
                      style: LammaType.labelSm.copyWith(color: color),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (pack.total > 0) ...[
                    const SizedBox(height: LammaSpace.xs),
                    Row(
                      children: [
                        Expanded(
                          child: LammaProgressBar(
                            value: pack.played / pack.total,
                            height: 6,
                            color: color,
                          ),
                        ),
                        const SizedBox(width: LammaSpace.sm),
                        Text(
                          '${pack.played} / ${pack.total}',
                          textDirection: TextDirection.ltr,
                          style: LammaType.statSm.copyWith(color: c.textMuted),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            Icon(LammaIcons.chevronEnd, size: LammaIconSize.sm, color: c.textMuted),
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
          child: Padding(
            padding: const EdgeInsets.all(LammaSpace.xl),
            child: Text(
              describeError(context, error),
              style: LammaType.bodyMd.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
          ),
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
        child: Padding(
          padding: const EdgeInsets.all(LammaSpace.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Mascot(size: 130, mood: MascotMood.thinking),
              const SizedBox(height: LammaSpace.lg),
              Text(
                l10n.packBuilding,
                style: LammaType.titleLg.copyWith(color: c.textPrimary),
                textAlign: TextAlign.center,
              ),
            ],
          ),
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
              const SizedBox(height: LammaSpace.md),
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
    final themeIcon = category?['icon']?.toString() ?? '';
    return ListView(
      padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, LammaSpace.xxl),
      children: [
        PopIn(
          child: EmojiText(pack.title, style: LammaType.displayMd.copyWith(color: c.textPrimary)),
        ),
        if (themeText.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.xs),
          Row(
            children: [
              LammaEmoji(themeIcon.isEmpty ? '🗂️' : themeIcon, size: LammaIconSize.md),
              const SizedBox(width: LammaSpace.xs + 2),
              Expanded(
                child: Text(themeText, style: LammaType.labelLg.copyWith(color: c.saffronText)),
              ),
            ],
          ),
        ],
        if (pack.description.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.sm),
          EmojiText(pack.description, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
        ],
        const SizedBox(height: LammaSpace.lg),
        LammaProgressBar(value: pack.total == 0 ? 0 : pack.played / pack.total, color: c.correct),
        const SizedBox(height: LammaSpace.xs),
        Text(
          l10n.packProgress(pack.played, pack.total),
          style: LammaType.labelSm.copyWith(color: c.textMuted),
        ),
        const SizedBox(height: LammaSpace.xl),
        for (final (i, item) in pack.items.indexed)
          StaggerIn(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: LammaSpace.md),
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
                          top: LammaSpace.sm,
                          end: LammaSpace.sm,
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: c.surface,
                              shape: const CircleBorder(),
                            ),
                            child: Icon(
                              LammaIcons.checkCircle,
                              size: LammaIconSize.md,
                              color: c.correct,
                              semanticLabel: l10n.done,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (item.isAiWritten)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: LammaSpace.sm,
                        top: LammaSpace.xs,
                      ),
                      child: Row(
                        children: [
                          const LammaEmoji('🤖', size: LammaIconSize.sm),
                          const SizedBox(width: LammaSpace.xs),
                          Expanded(
                            child: Text(
                              l10n.writtenByAi,
                              style: LammaType.labelSm.copyWith(color: c.textSecondary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            color: item.reaction == 'up' ? c.correct : c.textMuted,
                            icon: Icon(
                              item.reaction == 'up' ? LammaIcons.thumbUpFilled : LammaIcons.thumbUp,
                              size: LammaIconSize.md,
                            ),
                            onPressed: () => _react(context, ref, 'up', quizId: item.quiz.id),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            color: item.reaction == 'down' ? c.wrong : c.textMuted,
                            icon: Icon(
                              item.reaction == 'down'
                                  ? LammaIcons.thumbDownFilled
                                  : LammaIcons.thumbDown,
                              size: LammaIconSize.md,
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
        const SizedBox(height: LammaSpace.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.filledTonal(
              iconSize: LammaIconSize.xl,
              icon: Icon(pack.reaction == 'up' ? LammaIcons.thumbUpFilled : LammaIcons.thumbUp),
              onPressed: () => _react(context, ref, 'up'),
            ),
            const SizedBox(width: LammaSpace.lg),
            IconButton.filledTonal(
              iconSize: LammaIconSize.xl,
              icon: Icon(
                pack.reaction == 'down' ? LammaIcons.thumbDownFilled : LammaIcons.thumbDown,
              ),
              onPressed: () => _react(context, ref, 'down'),
            ),
          ],
        ),
      ],
    );
  }
}
