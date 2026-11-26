import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../quiz/domain/quiz_document.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import '../inputs/discrete_inputs.dart';
import 'common.dart';

/// CLICKABLE: prompt list on top, shuffled chip pool below. A right chip
/// fills its row; Trivia Bingo swaps the list for the card.
class ClickablePool extends ConsumerWidget {
  const ClickablePool({required this.args, super.key});

  final PlayArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final items = ref.watch(playSessionProvider(args).select((s) => s.items));
    final pool = ref.watch(
      playSessionProvider(args).select((s) => s.doc?.pool ?? const <Option>[]),
    );
    final seed = ref.watch(playSessionProvider(args).select((s) => s.seed));
    final used = ref.watch(
      playSessionProvider(args).select(
        (s) =>
            s.answers.values.map((a) => a.payload.toJson()['regionId']).whereType<String>().toSet(),
      ),
    );
    final wrong = ref.watch(playSessionProvider(args).select((s) => s.wrongAttempts));
    final bingo = ref.watch(playSessionProvider(args).select((s) => s.bingo));
    final marked = ref.watch(playSessionProvider(args).select((s) => s.bingoMarked));
    final openIds = ref.watch(playSessionProvider(args).select((s) => s.openItemIds));
    final shuffled = List<Option>.of(pool)..shuffle(math.Random(seed));
    final notifier = ref.read(playSessionProvider(args).notifier);
    final shake = ShakeController();

    void tap(String id) {
      final hit = notifier.answerChip(id);
      if (hit != null) {
        ref.read(hapticsProvider).correct();
        ref.read(sfxServiceProvider).play(Sfx.correct);
        SparkleBurst.fromWidget(context);
      } else {
        ref.read(hapticsProvider).wrong();
        ref.read(sfxServiceProvider).play(Sfx.wrong);
        shake.shake();
      }
    }

    if (bingo != null) {
      final n = bingo.size;
      final current = openIds.isEmpty ? null : items.firstWhere((i) => i.id == openIds.first);
      return Column(
        children: [
          PromptBanner(item: current, index: items.length - openIds.length, total: items.length),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(LammaSpace.gutter),
              child: AspectRatio(
                aspectRatio: 1,
                child: GridView.count(
                  crossAxisCount: n,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (final cell in bingo.cells)
                      _BingoCell(
                        text: cell.text ?? '',
                        marked: marked.contains(cell.id),
                        onTap: marked.contains(cell.id) ? null : () => tap(cell.id),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        Expanded(
          flex: 5,
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, 8),
            itemCount: items.length,
            itemExtent: 48,
            itemBuilder: (context, i) => _PromptRow(args: args, item: items[i], pool: pool),
          ),
        ),
        Divider(color: c.outline),
        Expanded(
          flex: 6,
          child: Shake(
            controller: shake,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(LammaSpace.gutter),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (i, o) in shuffled.indexed)
                    if (!used.contains(o.id))
                      StaggerIn(
                        index: i,
                        child: Squishy(
                          onTap: () => tap(o.id),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: ShapeDecoration(
                              color: wrong.contains(o.id) ? c.wrongSoft : c.surface,
                              shape: StadiumBorder(
                                side: BorderSide(
                                  color: wrong.contains(o.id) ? c.wrong : c.outlineStrong,
                                ),
                              ),
                            ),
                            child: Text(
                              o.text ?? '',
                              style: LammaType.titleMd.copyWith(color: c.textPrimary),
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PromptRow extends ConsumerWidget {
  const _PromptRow({required this.args, required this.item, required this.pool});

  final PlayArgs args;
  final QuizItem item;
  final List<Option> pool;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final answer = ref.answerOf(args, item.id);
    final chipId = answer?.payload.toJson()['regionId'] as String?;
    final text = chipId == null
        ? null
        : pool.where((o) => o.id == chipId).map((o) => o.text).firstOrNull;
    return RepaintBoundary(
      child: Row(
        children: [
          Expanded(
            child: Text(
              item.prompt.text ?? '',
              style: LammaType.titleMd.copyWith(color: c.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: LammaSpace.sm),
          AnswerSlot(text: text, state: pickStateOf(answer), compact: true),
        ],
      ),
    );
  }
}

class _BingoCell extends StatelessWidget {
  const _BingoCell({required this.text, required this.marked, required this.onTap});

  final String text;
  final bool marked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Squishy(
      onTap: onTap,
      enabled: onTap != null,
      child: AnimatedContainer(
        duration: Motion.bouncy,
        curve: Motion.back,
        decoration: ShapeDecoration(
          color: marked ? c.correct : c.surface,
          shape: LammaShape.squircle(
            LammaRadius.sm,
            side: BorderSide(color: marked ? c.correct : c.outline),
          ),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(LammaSpace.xs),
        child: Text(
          marked ? '✓' : text,
          style: LammaType.labelMd.copyWith(color: marked ? c.onCorrect : c.textPrimary),
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
