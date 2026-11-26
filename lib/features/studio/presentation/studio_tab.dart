import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/quiz_style.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../../quiz/presentation/format_label.dart';
import '../data/studio_repository.dart';

enum _Filter { drafts, published }

/// Studio: make quizzes and modes; my drafts and published quizzes.
class StudioTab extends ConsumerStatefulWidget {
  const StudioTab({super.key});

  @override
  ConsumerState<StudioTab> createState() => _StudioTabState();
}

class _StudioTabState extends ConsumerState<StudioTab> {
  _Filter? _filter;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final searching = _query.isNotEmpty;
    final drafts = searching
        ? ref.watch(myDraftsSearchProvider(_query))
        : ref.watch(myDraftsProvider);
    final modeBuilderOn = ref.watch(flagProvider(FlagKeys.modeBuilder));
    return RefreshIndicator(
      color: c.saffron,
      backgroundColor: c.surface,
      onRefresh: () async {
        ref.invalidate(myDraftsProvider);
        await (searching
            ? ref.read(myDraftsSearchProvider(_query).future)
            : ref.read(myDraftsProvider.future));
      },
      child: ListView(
        padding: EdgeInsets.only(bottom: LammaSpace.lg + MediaQuery.paddingOf(context).bottom),
        children: [
          PageHeader(title: l10n.tabStudio),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SignInBanner(),
                if (ref.watch(authControllerProvider.select((s) => s.isGuest)))
                  const SizedBox(height: LammaSpace.md),
                StaggerIn(
                  index: 0,
                  child: FeatureCard(
                    emoji: '📝',
                    hero: true,
                    hue: PaneHue.amethyst,
                    title: l10n.newQuiz,
                    onTap: () => _newQuiz(context),
                  ),
                ),
                if (modeBuilderOn) ...[
                  const SizedBox(height: LammaSpace.md),
                  StaggerIn(
                    index: 1,
                    child: FeatureCard(
                      emoji: '🛠',
                      hue: PaneHue.indigo,
                      title: l10n.modes,
                      subtitle: l10n.modesSubtitle,
                      onTap: () => context.push(Routes.modes),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: LammaSpace.md),
          ListSearchField(
            hint: l10n.searchMyQuizzesHint,
            onQuery: (q) => setState(() => _query = q),
          ),
          FilterChipRail<_Filter>(
            items: _Filter.values,
            selected: _filter,
            allLabel: l10n.all,
            label: (f) => switch (f) {
              _Filter.drafts => l10n.drafts,
              _Filter.published => l10n.published,
            },
            onSelected: (f) => setState(() => _filter = f),
          ),
          const SizedBox(height: LammaSpace.sm),
          ...drafts.when(
            loading: () => [const Center(child: CircularProgressIndicator())],
            error: (e, _) => [
              Padding(
                padding: const EdgeInsets.all(LammaSpace.gutter),
                child: Text(describeError(context, e)),
              ),
            ],
            data: (all) {
              final list = [
                for (final q in all)
                  if (switch (_filter) {
                    null => true,
                    _Filter.drafts => (q.status ?? 'DRAFT') == 'DRAFT',
                    _Filter.published => (q.status ?? 'DRAFT') != 'DRAFT',
                  })
                    q,
              ];
              if (list.isEmpty) {
                final fresh = all.isEmpty && !searching;
                return [
                  EmptyState(
                    mood: MascotMood.thinking,
                    title: searching
                        ? l10n.noResults
                        : all.isEmpty
                        ? l10n.noQuizzesYet
                        : l10n.noQuizzesHere,
                    actionLabel: fresh ? l10n.newQuiz : null,
                    actionIcon: LammaIcons.add,
                    onAction: () => _newQuiz(context),
                  ),
                ];
              }
              return [
                for (final (i, q) in list.indexed)
                  StaggerIn(
                    index: i + 2,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        LammaSpace.gutter,
                        0,
                        LammaSpace.gutter,
                        LammaSpace.sm,
                      ),
                      child: Stack(
                        children: [
                          QuizCardTile(
                            card: q,
                            horizontal: true,
                            onTap: () => context.push(Routes.studioQuiz(q.id)),
                          ),
                          PositionedDirectional(
                            top: LammaSpace.sm,
                            end: LammaSpace.sm,
                            child: _StatusChip(status: q.status ?? 'DRAFT'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ];
            },
          ),
        ],
      ),
    );
  }

  Future<void> _newQuiz(BuildContext context) async {
    final result = await showModalBottomSheet<(String, QuizFormat)>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => const _NewQuizSheet(),
    );
    if (result == null) return;
    try {
      final draft = await ref
          .read(studioRepositoryProvider)
          .create(
            title: result.$1,
            format: result.$2.wire,
            lang: ref.read(localeControllerProvider).wire,
          );
      ref.invalidate(myDraftsProvider);
      if (context.mounted) unawaited(context.push(Routes.studioQuiz(draft.card.id)));
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}

/// A quiz's status in words, with the colour its chip takes.
(Color, String) quizStatusStyle(BuildContext context, String status) {
  final c = context.colors;
  final l10n = context.l10n;
  return switch (status) {
    'DRAFT' => (c.textMuted, l10n.versionDraft),
    'REVIEW' => (c.coinText, l10n.statusReview),
    'LAB' => (c.lagoon, l10n.statusLab),
    'PUBLISHED' => (c.correct, l10n.statusPublished),
    'CURATOR_PICK' => (c.correct, l10n.pickCurator),
    'EDITOR_PICK' => (c.correct, l10n.pickEditor),
    'FEATURED' => (c.correct, l10n.pickFeatured),
    'UNLISTED' => (c.lilac, l10n.statusUnlisted),
    'REMOVED' => (c.wrong, l10n.statusRemoved),
    'PRIVATE' => (c.textSecondary, l10n.statusPrivate),
    _ => (c.lilac, status),
  };
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (color, label) = quizStatusStyle(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm, vertical: 2),
      decoration: ShapeDecoration(
        // Opaque: the chip lies over the tile's text.
        color: Color.alphaBlend(color.withValues(alpha: 0.18), context.colors.surface),
        shape: StadiumBorder(side: BorderSide(color: color)),
      ),
      child: Text(label, style: LammaType.labelSm.copyWith(color: color)),
    );
  }
}

/// The quiz formats as a two-column grid: each one's picture in a tinted tile, then its name.
class FormatGrid extends StatelessWidget {
  const FormatGrid({required this.isSelected, required this.onTap, super.key});

  final bool Function(QuizFormat format) isSelected;
  final ValueChanged<QuizFormat> onTap;

  static const double _pad = LammaSpace.sm;
  static const double _art = 36;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final scaler = MediaQuery.textScalerOf(context);
    // Room for a two-line name, so every tile in the grid is the same height.
    final lines = 2 * scaler.scale(LammaType.labelLg.fontSize!) * LammaType.labelLg.height!;
    final height = math.max(_art, lines) + 2 * _pad + 2;
    return LayoutBuilder(
      builder: (context, box) {
        final width = (box.maxWidth - LammaSpace.sm) / 2;
        return Wrap(
          spacing: LammaSpace.sm,
          runSpacing: LammaSpace.sm,
          children: [
            for (final f in QuizFormat.values.where((f) => f != QuizFormat.unknown))
              SizedBox(
                width: width,
                height: height,
                child: Semantics(
                  button: true,
                  selected: isSelected(f),
                  child: GlowCard(
                    onTap: () => onTap(f),
                    padding: const EdgeInsets.all(_pad),
                    borderSide: isSelected(f) ? BorderSide(color: c.saffron, width: 2) : null,
                    child: Row(
                      children: [
                        Container(
                          width: _art,
                          height: _art,
                          alignment: Alignment.center,
                          decoration: ShapeDecoration(
                            color: Color.alphaBlend(
                              context.pane(formatHue(f)).top.withValues(alpha: 0.12),
                              c.surface,
                            ),
                            shape: LammaShape.squircle(LammaRadius.inner(LammaRadius.lg, _pad)),
                          ),
                          child: LammaEmoji(f.emoji, size: 22),
                        ),
                        const SizedBox(width: LammaSpace.sm),
                        Expanded(
                          child: Text(
                            f.label(l10n),
                            style: LammaType.labelLg.copyWith(
                              color: isSelected(f) ? c.saffronText : c.textPrimary,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _NewQuizSheet extends StatefulWidget {
  const _NewQuizSheet();

  @override
  State<_NewQuizSheet> createState() => _NewQuizSheetState();
}

class _NewQuizSheetState extends State<_NewQuizSheet> {
  final _title = TextEditingController();
  QuizFormat _format = QuizFormat.classic;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        LammaSpace.gutter,
        LammaSpace.sm,
        LammaSpace.gutter,
        LammaSpace.gutter +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.newQuiz, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
          const SizedBox(height: LammaSpace.lg),
          LammaTextField(
            label: l10n.name,
            hint: l10n.quizTitleHint,
            controller: _title,
            autofocus: true,
          ),
          const SizedBox(height: LammaSpace.lg),
          Text(l10n.chooseFormat, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
          const SizedBox(height: LammaSpace.sm),
          FormatGrid(isSelected: (f) => _format == f, onTap: (f) => setState(() => _format = f)),
          const SizedBox(height: LammaSpace.xl),
          ListenableBuilder(
            listenable: _title,
            builder: (context, _) => LammaButton(
              label: l10n.getStarted,
              onPressed: _title.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(context, (_title.text.trim(), _format)),
            ),
          ),
        ],
      ),
    );
  }
}
