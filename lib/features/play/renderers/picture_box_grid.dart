import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/lamma_emoji.dart';
import '../../quiz/domain/quiz_document.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import 'common.dart';

/// PICTURE_BOX: covered boxes with the prompt under each; a correct typed
/// answer flips the box to the picture the server reveals.
class PictureBoxGrid extends ConsumerWidget {
  const PictureBoxGrid({required this.args, super.key});

  final PlayArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(playSessionProvider(args).select((s) => s.items));
    final cols = items.length <= 4 ? 2 : 3;
    return GridView.builder(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.85,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) => _Box(args: args, item: items[i], index: i),
    );
  }
}

class _Box extends ConsumerStatefulWidget {
  const _Box({required this.args, required this.item, required this.index});

  final PlayArgs args;
  final QuizItem item;
  final int index;

  @override
  ConsumerState<_Box> createState() => _BoxState();
}

class _BoxState extends ConsumerState<_Box> {
  String? _url;
  bool _requested = false;
  bool _revealed = false;

  Future<void> _reveal() async {
    if (_requested) return;
    _requested = true;
    final mediaId = await ref
        .read(playSessionProvider(widget.args).notifier)
        .revealMedia(widget.item.id);
    if (!mounted) return;
    setState(() {
      _url = ref.mediaUrl(widget.args, mediaId);
      _revealed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final answer = ref.answerOf(widget.args, widget.item.id);
    if (answer?.correct == true && !_requested) _reveal();
    return RepaintBoundary(
      child: StaggerIn(
        index: widget.index,
        child: FlipCard(
          flipped: _revealed,
          duration: Motion.slow,
          front: Container(
            decoration: ShapeDecoration(
              color: c.surfaceRaised,
              shape: LammaShape.squircle(
                LammaRadius.md,
                side: BorderSide(color: answer?.correct == true ? c.correct : c.outline),
              ),
            ),
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                LammaEmoji(answer?.correct == true ? '🎉' : '❓', size: 44),
                const SizedBox(height: LammaSpace.sm),
                Text(
                  widget.item.prompt.text ?? '',
                  style: LammaType.labelLg.copyWith(color: c.textPrimary),
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          back: ClipRRect(
            borderRadius: BorderRadius.circular(LammaRadius.md),
            child: _url == null
                ? ColoredBox(
                    color: c.correctSoft,
                    child: IconTheme.merge(
                      data: IconThemeData(color: c.correct),
                      child: const Center(child: Icon(LammaIcons.checkCircle, size: 44)),
                    ),
                  )
                : CachedNetworkImage(imageUrl: _url!, fit: BoxFit.cover),
          ),
        ),
      ),
    );
  }
}
