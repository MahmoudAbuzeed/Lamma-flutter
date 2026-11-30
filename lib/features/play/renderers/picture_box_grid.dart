import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/lamma_emoji.dart';
import '../../../shared/widgets/media_credit.dart';
import '../../quiz/domain/quiz_document.dart';
import '../domain/answer_payload.dart';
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
  String? _mediaId;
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
      _mediaId = mediaId;
      _url = ref.mediaUrl(widget.args, mediaId);
      _revealed = true;
    });
  }

  /// The name under a found picture: the server's answer, else what was typed.
  String? _found(ItemAnswer? answer) {
    final revealed = answer?.reveal?.text;
    if (revealed != null && revealed.trim().isNotEmpty) return revealed;
    return switch (answer?.payload) {
      TextAnswer(:final text) => text,
      _ => null,
    };
  }

  /// A box holds three lines of its clue; the whole clue (and a found picture, large) opens
  /// in a sheet.
  void _open(ItemAnswer? answer) {
    final c = context.colors;
    final found = answer?.correct == true ? _found(answer) : null;
    final credit = ref.mediaCredit(widget.args, _mediaId);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            0,
            LammaSpace.gutter,
            LammaSpace.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_url case final url?) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(LammaRadius.md),
                  child: SizedBox(
                    height: 220,
                    child: WithMediaCredit(
                      credit: credit,
                      fill: true,
                      child: CachedNetworkImage(imageUrl: url, fit: BoxFit.cover),
                    ),
                  ),
                ),
                const SizedBox(height: LammaSpace.md),
              ],
              if (found != null) ...[
                Row(
                  children: [
                    Icon(LammaIcons.checkCircle, color: c.correct),
                    const SizedBox(width: LammaSpace.sm),
                    Expanded(
                      child: Text(found, style: LammaType.titleLg.copyWith(color: c.correct)),
                    ),
                  ],
                ),
                const SizedBox(height: LammaSpace.sm),
              ],
              Text(
                widget.item.prompt.text ?? '',
                style: LammaType.bodyLg.copyWith(color: c.textPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final answer = ref.answerOf(widget.args, widget.item.id);
    if (answer?.correct == true && !_requested) _reveal();
    final found = _found(answer);
    return RepaintBoundary(
      child: StaggerIn(
        index: widget.index,
        child: Semantics(
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _open(answer),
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
              // The faces sit in a loose stack: the picture is told to fill the box, and the
              // name rides along its foot.
              back: SizedBox.expand(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(LammaRadius.md),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_url == null)
                        ColoredBox(
                          color: c.correctSoft,
                          child: IconTheme.merge(
                            data: IconThemeData(color: c.correct),
                            child: const Center(child: Icon(LammaIcons.checkCircle, size: 44)),
                          ),
                        )
                      else
                        CachedNetworkImage(imageUrl: _url!, fit: BoxFit.cover),
                      if (found != null)
                        PositionedDirectional(
                          start: 0,
                          end: 0,
                          bottom: 0,
                          child: ColoredBox(
                            color: c.correct,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: LammaSpace.xs,
                                vertical: 4,
                              ),
                              child: Text(
                                found,
                                style: LammaType.labelMd.copyWith(color: c.onCorrect),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
