import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/quiz_document.dart';
import '../domain/answer_payload.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import 'common.dart';

/// SORTABLE: drag chips into buckets (or tap a chip, then a bucket); submit once.
class SortableBuckets extends ConsumerStatefulWidget {
  const SortableBuckets({required this.args, super.key});

  final PlayArgs args;

  @override
  ConsumerState<SortableBuckets> createState() => _SortableBucketsState();
}

class _SortableBucketsState extends ConsumerState<SortableBuckets> {
  final Map<String, String> _assignments = {};
  String? _selected;

  void _assign(String itemId, String bucketId) {
    setState(() {
      _assignments[itemId] = bucketId;
      _selected = null;
    });
    ref.read(hapticsProvider).correct();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = ref.watch(playSessionProvider(widget.args).select((s) => s.items));
    final buckets = ref.watch(
      playSessionProvider(widget.args).select((s) => s.doc?.buckets ?? const <Option>[]),
    );
    final answers = ref.watch(playSessionProvider(widget.args).select((s) => s.answers));
    final submitted = answers.isNotEmpty;
    final pool = items.where((i) => !_assignments.containsKey(i.id)).toList();
    Widget chip(QuizItem item, {bool inBucket = false}) {
      final a = answers[item.id];
      final color = a?.correct == true ? c.correct : (a?.correct == false ? c.wrong : null);
      final body = Container(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
        decoration: ShapeDecoration(
          color:
              color?.withValues(alpha: 0.18) ??
              (_selected == item.id ? c.saffron.withValues(alpha: 0.2) : c.surface),
          shape: StadiumBorder(
            side: BorderSide(color: color ?? (_selected == item.id ? c.saffron : c.outlineStrong)),
          ),
        ),
        child: Text(
          item.prompt.text ?? '',
          style: LammaType.labelLg.copyWith(color: color ?? c.textPrimary),
        ),
      );
      if (submitted) return body;
      return LongPressDraggable<String>(
        data: item.id,
        delay: const Duration(milliseconds: 120),
        feedback: Material(
          color: Colors.transparent,
          child: Transform.scale(scale: 1.05, child: body),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: body),
        child: Squishy(
          onTap: () => setState(() => _selected = _selected == item.id ? null : item.id),
          child: body,
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          flex: 6,
          child: GridView.count(
            crossAxisCount: buckets.length <= 2 ? buckets.length.clamp(1, 2) : 2,
            padding: const EdgeInsets.all(LammaSpace.gutter),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: buckets.length <= 2 ? 1.1 : 1.3,
            children: [
              for (final b in buckets)
                DragTarget<String>(
                  onWillAcceptWithDetails: (_) => !submitted,
                  onAcceptWithDetails: (d) => _assign(d.data, b.id),
                  builder: (context, candidates, _) {
                    final hover = candidates.isNotEmpty;
                    return Squishy(
                      onTap: _selected == null ? null : () => _assign(_selected!, b.id),
                      child: AnimatedContainer(
                        duration: Motion.fast,
                        padding: const EdgeInsets.all(LammaSpace.sm),
                        decoration: ShapeDecoration(
                          color: hover ? c.saffron.withValues(alpha: 0.15) : c.surfaceRaised,
                          shape: LammaShape.squircle(
                            LammaRadius.md,
                            side: BorderSide(
                              color: hover || _selected != null ? c.saffron : c.outline,
                              width: hover ? 2 : 1,
                            ),
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              b.text ?? '',
                              style: LammaType.titleMd.copyWith(color: c.textPrimary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            Expanded(
                              child: SingleChildScrollView(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final i in items)
                                      if (_assignments[i.id] == b.id) chip(i, inBucket: true),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        Divider(color: c.outline),
        Expanded(
          flex: 4,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(LammaSpace.gutter),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, item) in pool.indexed) StaggerIn(index: i, child: chip(item)),
              ],
            ),
          ),
        ),
        if (!submitted)
          Padding(
            padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, 12),
            child: LammaButton(
              label: context.l10n.confirmAnswer,
              icon: const Icon(LammaIcons.check),
              onPressed: pool.isEmpty
                  ? () async {
                      if (!await confirmLockIn(context) || !mounted) return;
                      ref
                          .read(playSessionProvider(widget.args).notifier)
                          .answerAll(BucketsAnswer(Map.of(_assignments)));
                    }
                  : null,
            ),
          ),
      ],
    );
  }
}
