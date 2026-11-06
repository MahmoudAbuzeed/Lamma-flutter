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
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../data/studio_repository.dart';

/// Studio: my drafts and published quizzes, new quiz, mode builder entry.
class StudioTab extends ConsumerWidget {
  const StudioTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final drafts = ref.watch(myDraftsProvider);
    final isGuest = ref.watch(authControllerProvider.select((s) => s.isGuest));
    final modeBuilderOn = ref.watch(flagProvider(FlagKeys.modeBuilder));
    return RefreshIndicator(
      color: c.saffron,
      backgroundColor: c.surface,
      onRefresh: () async {
        ref.invalidate(myDraftsProvider);
        await ref.read(myDraftsProvider.future);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 8, LammaSpace.gutter, 32),
        children: [
          SafeArea(
            bottom: false,
            child: Text(l10n.tabStudio, style: LammaType.displayLg.copyWith(color: c.textPrimary)),
          ),
          const SizedBox(height: 12),
          StaggerIn(
            index: 0,
            child: LammaButton(
              label: '✨  +',
              icon: const Icon(Icons.add_rounded),
              onPressed: () => _newQuiz(context, ref),
            ),
          ),
          if (modeBuilderOn) ...[
            const SizedBox(height: 10),
            StaggerIn(
              index: 1,
              child: LammaButton(
                label: '🎛️  ${l10n.modes}',
                kind: LammaButtonKind.secondary,
                onPressed: () => context.push(Routes.modes),
              ),
            ),
          ],
          if (isGuest)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(l10n.guestNudge, style: LammaType.labelLg.copyWith(color: c.textMuted)),
            ),
          const SizedBox(height: 20),
          ...drafts.when(
            loading: () => [const Center(child: CircularProgressIndicator())],
            error: (e, _) => [Text(describeError(context, e))],
            data: (list) => list.isEmpty
                ? [const Center(child: Mascot(size: 110, mood: MascotMood.thinking))]
                : [
                    for (final (i, q) in list.indexed)
                      StaggerIn(
                        index: i + 2,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Stack(
                            children: [
                              QuizCardTile(
                                card: q,
                                horizontal: true,
                                onTap: () => context.push(Routes.studioQuiz(q.id)),
                              ),
                              PositionedDirectional(
                                top: 6,
                                end: 10,
                                child: _StatusChip(status: q.status ?? 'DRAFT'),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
          ),
        ],
      ),
    );
  }

  Future<void> _newQuiz(BuildContext context, WidgetRef ref) async {
    final result = await showModalBottomSheet<(String, QuizFormat)>(
      context: context,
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

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = switch (status) {
      'DRAFT' => c.textMuted,
      'REVIEW' => c.coinText,
      'LAB' => c.lagoon,
      'CURATOR_PICK' || 'EDITOR_PICK' || 'FEATURED' => c.correct,
      'REMOVED' => c.wrong,
      _ => c.lilac,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.18),
        shape: StadiumBorder(side: BorderSide(color: color)),
      ),
      child: Text(
        status.toLowerCase().replaceAll('_', ' '),
        style: LammaType.labelSm.copyWith(color: color),
      ),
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
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LammaTextField(label: l10n.name, controller: _title, autofocus: true),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in QuizFormat.values.where((f) => f != QuizFormat.unknown))
                ChoiceChip(
                  label: Text('${f.emoji} ${f.wire.toLowerCase().replaceAll('_', ' ')}'),
                  selected: _format == f,
                  onSelected: (_) => setState(() => _format = f),
                ),
            ],
          ),
          const SizedBox(height: 16),
          LammaButton(
            label: l10n.ok,
            onPressed: _title.text.trim().isEmpty
                ? null
                : () => Navigator.pop(context, (_title.text.trim(), _format)),
          ),
          if (_title.text.trim().isEmpty) const SizedBox(height: 4),
          ListenableBuilder(listenable: _title, builder: (_, _) => const SizedBox.shrink()),
          Text(_format.wire, style: LammaType.labelSm.copyWith(color: c.textMuted)),
        ],
      ),
    );
  }
}
