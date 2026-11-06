import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/presentation/mode_style.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';

typedef _Peek = (int answered, bool? lastCorrect, int streak, bool revealing, double? closeness);

/// A small Nour in the HUD, in the mode's costume, reacting to the last answer. One selector
/// per answer; a speech bubble floats below it during the reveal hold.
class MascotPeek extends ConsumerStatefulWidget {
  const MascotPeek({required this.args, super.key, this.size = 36});

  final PlayArgs args;
  final double size;

  @override
  ConsumerState<MascotPeek> createState() => _MascotPeekState();
}

class _MascotPeekState extends ConsumerState<MascotPeek> {
  final _link = LayerLink();
  final _bubble = OverlayPortalController();
  String? _line;

  static _Peek _select(PlaySessionState s) =>
      (s.answers.length, s.lastAnswer?.correct, s.streak, s.isRevealing, s.lastAnswer?.closeness);

  static bool _milestone(int streak) => streak == 3 || streak == 5 || streak == 10;

  @override
  void initState() {
    super.initState();
    ref.listenManual(playSessionProvider(widget.args).select(_select), (_, next) => _react(next));
  }

  void _react(_Peek p) {
    final (count, correct, streak, revealing, closeness) = p;
    final l10n = context.l10n;
    final line = !revealing || count == 0
        ? null
        : switch (correct) {
            true =>
              _milestone(streak)
                  ? l10n.streakCount(streak)
                  : (count.isEven ? l10n.reactNice : l10n.reactGreat),
            false => count.isEven ? l10n.reactNextTime : l10n.reactOops,
            null => closeness != null && closeness >= 0.7 ? l10n.reactClose : null,
          };
    if (line == _line) return;
    setState(() => _line = line);
    if (line == null) {
      _bubble.hide();
    } else {
      _bubble.show();
    }
  }

  @override
  Widget build(BuildContext context) {
    final (count, correct, streak, _, _) = ref.watch(
      playSessionProvider(widget.args).select(_select),
    );
    final costume = ref.watch(
      playSessionProvider(widget.args).select((s) => s.mode?.costume ?? MascotCostume.none),
    );
    final mood = count == 0
        ? MascotMood.thinking
        : switch (correct) {
            true => _milestone(streak) ? MascotMood.cheer : MascotMood.happy,
            false => MascotMood.oops,
            null => MascotMood.thinking,
          };
    return RepaintBoundary(
      child: CompositedTransformTarget(
        link: _link,
        child: OverlayPortal(
          controller: _bubble,
          overlayChildBuilder: (_) => _Bubble(link: _link, text: _line ?? ''),
          child: Mascot(size: widget.size, mood: mood, costume: costume, animate: false),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.link, required this.text});

  final LayerLink link;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: CompositedTransformFollower(
        link: link,
        showWhenUnlinked: false,
        targetAnchor: Alignment.bottomCenter,
        followerAnchor: Alignment.topCenter,
        offset: const Offset(0, 2),
        child: IgnorePointer(
          child: PopIn(
            child: Material(
              type: MaterialType.transparency,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 220),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: ShapeDecoration(
                  color: c.surfaceRaised,
                  shape: LammaShape.squircle(LammaRadius.sm, side: BorderSide(color: c.outline)),
                ),
                child: Text(
                  text,
                  style: LammaType.labelLg.copyWith(color: c.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
