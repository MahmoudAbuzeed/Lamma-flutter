import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';

typedef _Peek = (int answered, bool? lastCorrect, int streak, bool revealing, double? closeness);

/// A small Nour in the HUD, reacting to the last answer. One selector
/// per answer; a speech bubble floats beside it, over the progress bar,
/// as the reveal hold begins. Below it, the bubble would sit on the page dots.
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

  /// A hold that waits for the player can last as long as a fact takes to read: the bubble
  /// says its line and goes, so it does not sit on the progress count all that time.
  static const _lineStays = Duration(milliseconds: 2200);
  Timer? _leave;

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
    _say(line);
    if (line != null) _leave = Timer(_lineStays, () => _say(null));
  }

  void _say(String? line) {
    _leave?.cancel();
    _leave = null;
    if (!mounted) return;
    setState(() => _line = line);
    if (line == null) {
      _bubble.hide();
    } else {
      _bubble.show();
    }
  }

  @override
  void dispose() {
    _leave?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (count, correct, streak, _, _) = ref.watch(
      playSessionProvider(widget.args).select(_select),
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
          child: Mascot(size: widget.size, mood: mood, animate: false),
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
    // The progress bar is on Nour's start side.
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: CompositedTransformFollower(
        link: link,
        showWhenUnlinked: false,
        targetAnchor: rtl ? Alignment.centerRight : Alignment.centerLeft,
        followerAnchor: rtl ? Alignment.centerLeft : Alignment.centerRight,
        offset: Offset(rtl ? 4 : -4, 0),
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
