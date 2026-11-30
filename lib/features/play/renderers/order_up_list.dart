import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/quiz_document.dart';
import '../domain/answer_payload.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import '../prompts/prompt_view.dart';
import 'common.dart';

/// ORDER_UP: drag rows into order, submit once.
class OrderUpList extends ConsumerStatefulWidget {
  const OrderUpList({required this.args, super.key});

  final PlayArgs args;

  @override
  ConsumerState<OrderUpList> createState() => _OrderUpListState();
}

class _OrderUpListState extends ConsumerState<OrderUpList> {
  List<QuizItem>? _order;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = ref.watch(playSessionProvider(widget.args).select((s) => s.items));
    final submitted = ref.watch(
      playSessionProvider(widget.args).select((s) => s.answers.isNotEmpty),
    );
    final answers = ref.watch(playSessionProvider(widget.args).select((s) => s.answers));
    _order ??= List.of(items);
    final order = _order!;
    // The quiz's description says what to order by; the items alone don't.
    final card = ref.watch(playSessionProvider(widget.args).select((s) => s.detail?.card));
    final about = card?.about;
    return Column(
      children: [
        if (about != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              LammaSpace.gutter,
              LammaSpace.sm,
              LammaSpace.gutter,
              0,
            ),
            child: SizedBox(
              width: double.infinity,
              child: Text(
                about,
                textDirection: AppLocale.directionFor(card!.lang),
                style: LammaType.titleMd.copyWith(color: c.textPrimary),
              ),
            ),
          ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.all(LammaSpace.gutter),
            itemCount: order.length,
            buildDefaultDragHandles: !submitted,
            proxyDecorator: (child, _, anim) => AnimatedBuilder(
              animation: anim,
              builder: (context, child) => Transform.scale(
                scale: 1 + 0.03 * anim.value,
                child: Material(color: Colors.transparent, child: child),
              ),
              child: child,
            ),
            onReorderStart: (_) => ref.read(hapticsProvider).tap(),
            onReorderItem: submitted
                ? (_, _) {}
                : (from, to) {
                    setState(() {
                      final item = order.removeAt(from);
                      order.insert(to, item);
                    });
                    ref.read(hapticsProvider).correct();
                  },
            itemBuilder: (context, i) {
              final item = order[i];
              final a = answers[item.id];
              final state = pickStateOf(a);
              return Padding(
                key: ValueKey(item.id),
                padding: const EdgeInsets.only(bottom: LammaSpace.sm),
                child: GlowCard(
                  glow: GlowLevel.none,
                  padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: 10),
                  border: true,
                  color: switch (state) {
                    _ when a?.correct == true => c.correctSoft,
                    _ when a?.correct == false => c.wrongSoft,
                    _ => null,
                  },
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: ShapeDecoration(
                          color: c.surfaceRaised,
                          shape: const CircleBorder(),
                        ),
                        child: Text(
                          '${i + 1}',
                          style: LammaType.labelLg.copyWith(color: c.textPrimary),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PromptView(
                          prompt: item.prompt,
                          compact: true,
                          mediaUrl: ref.mediaUrl(widget.args, item.prompt.mediaId),
                        ),
                      ),
                      if (submitted && a?.reveal?.orderIndex != null)
                        Text(
                          '→ ${a!.reveal!.orderIndex! + 1}',
                          style: LammaType.labelLg.copyWith(color: c.correct),
                        ),
                      if (!submitted) Icon(LammaIcons.dragHandle, color: c.textMuted),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (!submitted)
          Padding(
            padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, 12),
            child: LammaButton(
              label: context.l10n.confirmAnswer,
              icon: const Icon(LammaIcons.check),
              onPressed: () async {
                if (!await confirmLockIn(context) || !mounted) return;
                ref
                    .read(playSessionProvider(widget.args).notifier)
                    .answerAll(OrderAnswer(order.map((i) => i.id).toList()));
              },
            ),
          ),
      ],
    );
  }
}
