import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../quiz/domain/quiz_document.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import '../hud/play_hud.dart';
import '../inputs/discrete_inputs.dart';
import '../prompts/prompt_view.dart';
import 'common.dart';

/// CLASSIC: rows of prompt | hint columns | answer slot. Each row watches only
/// its own answer; the typed dock below the list fills rows on a hit.
class ClassicList extends ConsumerWidget {
  const ClassicList({required this.args, super.key});

  final PlayArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(playSessionProvider(args).select((s) => s.items));
    final columns = ref.watch(
      playSessionProvider(args).select((s) => s.doc?.visibleColumns ?? const <ColumnDef>[]),
    );
    final forced = ref.watch(
      playSessionProvider(args).select((s) => s.rules.order == OrderKind.forced),
    );
    final currentIndex = ref.watch(playSessionProvider(args).select((s) => s.currentIndex));
    final c = context.colors;
    return Column(
      children: [
        if (columns.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 4, LammaSpace.gutter, 4),
            child: Row(
              children: [
                const Expanded(flex: 3, child: SizedBox()),
                for (final col in columns)
                  Expanded(
                    flex: 2,
                    child: Text(col.label, style: LammaType.labelSm.copyWith(color: c.textMuted)),
                  ),
                const Expanded(flex: 3, child: SizedBox()),
              ],
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, 12),
            itemCount: items.length,
            itemExtent: 62,
            itemBuilder: (context, i) => _ClassicRow(
              args: args,
              item: items[i],
              columns: columns,
              locked: forced && i != currentIndex,
              isCurrent: forced && i == currentIndex,
            ),
          ),
        ),
      ],
    );
  }
}

class _ClassicRow extends ConsumerWidget {
  const _ClassicRow({
    required this.args,
    required this.item,
    required this.columns,
    required this.locked,
    required this.isCurrent,
  });

  final PlayArgs args;
  final QuizItem item;
  final List<ColumnDef> columns;
  final bool locked;
  final bool isCurrent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final answer = ref.answerOf(args, item.id);
    final hintsAllowed = ref.watch(playSessionProvider(args).select((s) => s.hintsAllowed));
    final hintDelay = ref.watch(
      playSessionProvider(args)
          .select((s) => s.rules.hints == HintsKind.afterSeconds ? s.rules.hintDelaySec : 0),
    );
    final revealed = ref.watch(
      playSessionProvider(args).select((s) => s.hintsRevealed.contains(item.id)),
    );
    final text = answer?.payload.toJson()['text'] as String? ?? (answer == null ? null : '•');
    final state = pickStateOf(answer);
    final fill = state == PickState.correct ? 1.0 : 0.0;
    return RepaintBoundary(
      child: Opacity(
        opacity: locked ? 0.45 : 1,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: fill),
            duration: Motion.base,
            curve: Motion.emphasized,
            builder: (context, v, child) => SweepFill(
              progress: v,
              color: c.correctSoft,
              borderRadius: BorderRadius.circular(LammaRadius.md),
              child: child,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md),
              decoration: ShapeDecoration(
                shape: LammaShape.squircle(
                  LammaRadius.md,
                  side: BorderSide(color: isCurrent ? c.saffron : c.outline),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: PromptView(
                      prompt: item.prompt,
                      dense: true,
                      mediaUrl: ref.mediaUrl(
                        args,
                        item.prompt.mediaId,
                        audio: item.prompt.kind.wire == 'audio',
                      ),
                    ),
                  ),
                  for (final col in columns)
                    Expanded(
                      flex: 2,
                      child: Text(
                        item.columns?[col.key] ?? '',
                        style: LammaType.labelLg.copyWith(color: c.textSecondary),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  Expanded(
                    flex: 3,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: answer == null && hintsAllowed && item.hint != null && columns.isEmpty
                          ? HintPill(
                              hint: item.hint!,
                              revealed: revealed,
                              delay: Duration(seconds: hintDelay),
                              onReveal: () =>
                                  ref.read(playSessionProvider(args).notifier).revealHint(item.id),
                            )
                          : AnswerSlot(text: text, state: state, compact: true),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
