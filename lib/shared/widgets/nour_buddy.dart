import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';
import 'lamma_emoji.dart';
import 'mascot.dart';

/// What Nour is doing and saying. The screen calls [say] as the player focuses a box,
/// submits, fails, succeeds or turns a page; [hop] makes her jump without a new line.
class NourBuddyController extends ChangeNotifier {
  NourBuddyController({this._mood = MascotMood.happy, this._line});

  MascotMood _mood;
  String? _line;
  int _hops = 0;

  MascotMood get mood => _mood;
  String? get line => _line;
  int get hops => _hops;

  void say(String? line, {MascotMood mood = MascotMood.happy, bool hop = false}) {
    if (line == _line && mood == _mood && !hop) return;
    _line = line;
    _mood = mood;
    if (hop) _hops++;
    notifyListeners();
  }

  void hop() {
    _hops++;
    notifyListeners();
  }
}

/// Nour beside her speech bubble: the cat on the start side, the bubble pointing at her.
/// Tapping her tells the next of [jokes] in a new mood.
class NourBuddy extends StatefulWidget {
  const NourBuddy({
    required this.controller,
    super.key,
    this.size = 96,
    this.jokes = const [],
    this.onTap,
    this.heroTag,
  });

  final NourBuddyController controller;
  final double size;
  final List<String> jokes;

  /// Runs after a tap on Nour, for the screen's sound and haptics.
  final VoidCallback? onTap;

  /// Lets Nour fly to the next screen's Nour; one per route.
  final Object? heroTag;

  @override
  State<NourBuddy> createState() => _NourBuddyState();
}

class _NourBuddyState extends State<NourBuddy> {
  static const _jokeMoods = [
    MascotMood.cheer,
    MascotMood.wow,
    MascotMood.happy,
    MascotMood.celebrate,
  ];
  int _joke = 0;

  void _tap() {
    final jokes = widget.jokes;
    if (jokes.isNotEmpty) {
      widget.controller.say(
        jokes[_joke % jokes.length],
        mood: _jokeMoods[_joke % _jokeMoods.length],
        hop: true,
      );
      _joke++;
    } else {
      widget.controller.hop();
    }
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final line = ctrl.line;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Squishy(
              onTap: _tap,
              pressedScale: 0.9,
              semanticLabel: line,
              child: _Hop(
                hops: ctrl.hops,
                child: widget.heroTag == null
                    ? Mascot(size: widget.size, mood: ctrl.mood)
                    : Hero(
                        tag: widget.heroTag!,
                        child: Mascot(size: widget.size, mood: ctrl.mood),
                      ),
              ),
            ),
            const SizedBox(width: LammaSpace.xs),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: widget.size * 0.45),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _BubbleSwitcher(line: line),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A jump with a squash on landing, replayed each time [hops] changes.
class _Hop extends StatelessWidget {
  const _Hop({required this.hops, required this.child});

  final int hops;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (hops == 0 || !context.motion.decor) return child;
    return child
        .animate(key: ValueKey(hops))
        .moveY(begin: 0, end: -18, duration: 180.ms, curve: Curves.easeOutQuad)
        .then()
        .moveY(begin: 0, end: 18, duration: 200.ms, curve: Curves.easeInQuad)
        .then()
        .custom(
          duration: 260.ms,
          builder: (_, v, child) {
            // A squash that settles: wide and short on landing, back to round.
            final s = math.sin(v * math.pi) * (1 - v);
            return Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.diagonal3Values(1 + 0.18 * s, 1 - 0.16 * s, 1),
              child: child,
            );
          },
        );
  }
}

class _BubbleSwitcher extends StatelessWidget {
  const _BubbleSwitcher({required this.line});

  final String? line;

  @override
  Widget build(BuildContext context) {
    final bubble = line == null
        ? const SizedBox.shrink(key: ValueKey('none'))
        : SpeechBubble(key: ValueKey(line), text: line!);
    if (!context.motion.structure) return bubble;
    final start = Directionality.of(context) == TextDirection.ltr
        ? Alignment.bottomLeft
        : Alignment.bottomRight;
    return AnimatedSize(
      duration: Motion.base,
      curve: Motion.standard,
      alignment: AlignmentDirectional.bottomStart,
      child: AnimatedSwitcher(
        duration: context.motion.decor ? Motion.bouncy : Motion.fast,
        switchInCurve: Motion.overshoot,
        switchOutCurve: Motion.exit,
        layoutBuilder: (current, previous) =>
            Stack(alignment: AlignmentDirectional.bottomStart, children: [...previous, ?current]),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation.drive(const _EarlyFade()),
          child: context.motion.decor
              ? ScaleTransition(scale: animation, alignment: start, child: child)
              : child,
        ),
        child: bubble,
      ),
    );
  }
}

/// Full opacity by the halfway point. The switch-in curve overshoots past 1, which a [Curve]
/// refuses, so the value is clamped instead.
class _EarlyFade extends Animatable<double> {
  const _EarlyFade();

  @override
  double transform(double t) => (t * 2).clamp(0.0, 1.0);
}

/// A paper speech bubble whose tail points to the start side, where Nour sits.
class SpeechBubble extends StatelessWidget {
  const SpeechBubble({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tailLeft = Directionality.of(context) == TextDirection.ltr;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: c.surface,
        shape: _BubbleBorder(
          radius: LammaRadius.md + context.feel.radiusBoost,
          tailLeft: tailLeft,
          side: BorderSide(color: c.hairline),
        ),
        shadows: LammaGlow.paper(context),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          LammaSpace.md + _BubbleBorder.tail,
          LammaSpace.sm,
          LammaSpace.md,
          LammaSpace.sm,
        ),
        child: () {
          final style = LammaType.labelLg.copyWith(
            color: c.textPrimary,
            fontWeight: FontWeight.w600,
          );
          final (body, tail) = splitTrailingEmoji(text);
          if (tail == null) return EmojiText(text, style: style);
          // A closing emoji sits beside the last line instead of wrapping onto one of its own.
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(child: EmojiText(body, style: style)),
              const SizedBox(width: LammaSpace.xs),
              EmojiText(tail, style: style),
            ],
          );
        }(),
      ),
    );
  }
}

final _letter = RegExp(r'\p{L}|\p{N}', unicode: true);

/// The words of [text] and its closing emoji, when it ends with one after a space.
@visibleForTesting
(String, String?) splitTrailingEmoji(String text) {
  final t = text.trimRight();
  final at = t.lastIndexOf(' ');
  if (at <= 0) return (text, null);
  final tail = t.substring(at + 1);
  if (_letter.hasMatch(tail)) return (text, null);
  return (t.substring(0, at).trimRight(), tail);
}

/// A rounded rectangle with a small tail at the bottom of one side. The tail lives inside the
/// box's own width, so the bubble's layout box is its painted box.
class _BubbleBorder extends ShapeBorder {
  const _BubbleBorder({required this.radius, required this.tailLeft, this.side = BorderSide.none});

  static const double tail = 9;

  final double radius;
  final bool tailLeft;
  final BorderSide side;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  Path _path(Rect rect) {
    final body = tailLeft
        ? Rect.fromLTRB(rect.left + tail, rect.top, rect.right, rect.bottom)
        : Rect.fromLTRB(rect.left, rect.top, rect.right - tail, rect.bottom);
    final r = math.min(radius, body.shortestSide / 2);
    final path = Path()..addRRect(RRect.fromRectAndRadius(body, Radius.circular(r)));
    final y = body.bottom - math.max(r, 14);
    final tailPath = tailLeft
        ? (Path()
            ..moveTo(body.left + 1, y - 10)
            ..quadraticBezierTo(body.left - tail * 0.2, y + 4, rect.left, y + 8)
            ..quadraticBezierTo(body.left + 2, y + 6, body.left + 1, y + 2)
            ..close())
        : (Path()
            ..moveTo(body.right - 1, y - 10)
            ..quadraticBezierTo(body.right + tail * 0.2, y + 4, rect.right, y + 8)
            ..quadraticBezierTo(body.right - 2, y + 6, body.right - 1, y + 2)
            ..close());
    return Path.combine(PathOperation.union, path, tailPath);
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _path(rect.deflate(side.width));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawPath(_path(rect.deflate(side.width / 2)), side.toPaint());
  }

  @override
  ShapeBorder scale(double t) =>
      _BubbleBorder(radius: radius * t, tailLeft: tailLeft, side: side.scale(t));
}
