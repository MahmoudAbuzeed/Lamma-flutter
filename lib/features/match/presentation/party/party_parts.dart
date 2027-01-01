import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../play/prompts/prompt_view.dart';
import '../../../quiz/domain/quiz_document.dart';
import '../../../quiz/domain/quiz_enums.dart';
import '../../domain/match_models.dart';
import 'party_format.dart';

/// A paper card with a title row; its rows run edge to edge underneath.
class PartyCard extends StatelessWidget {
  const PartyCard({
    required this.title,
    required this.children,
    super.key,
    this.trailing,
    this.onHelp,
  });

  final String title;
  final List<Widget> children;

  /// A count or a column caption at the end of the title row.
  final Widget? trailing;
  final VoidCallback? onHelp;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GlowCard(
      padding: const EdgeInsets.symmetric(vertical: LammaSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              LammaSpace.lg,
              0,
              LammaSpace.md,
              LammaSpace.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: LammaType.titleLg.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (onHelp != null)
                  IconButton(
                    tooltip: title,
                    visualDensity: VisualDensity.compact,
                    onPressed: onHelp,
                    icon: Icon(LammaIcons.question, color: c.textSecondary),
                  ),
                ?trailing,
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

/// One player's line inside a [PartyCard]. The viewer's own line is tinted.
class PartyRow extends StatelessWidget {
  const PartyRow({required this.children, super.key, this.mine = false, this.tint});

  final List<Widget> children;
  final bool mine;

  /// Overrides the viewer tint (a verdict's colour).
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fill =
        tint ?? (mine ? c.coin.withValues(alpha: c.coin.a * 0.16) : c.surface.withValues(alpha: 0));
    return AnimatedContainer(
      duration: context.motion.structure ? Motion.base : Duration.zero,
      curve: Motion.standard,
      margin: const EdgeInsets.symmetric(horizontal: LammaSpace.sm, vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm, vertical: LammaSpace.sm),
      constraints: const BoxConstraints(minHeight: 56),
      decoration: ShapeDecoration(color: fill, shape: LammaShape.squircle(LammaRadius.md)),
      child: Row(children: children),
    );
  }
}

/// A player's picture; the host wears the crown.
class PlayerFace extends StatelessWidget {
  const PlayerFace({
    required this.userId,
    required this.name,
    super.key,
    this.avatarUrl,
    this.host = false,
    this.size = 40,
  });

  final String? userId;
  final String name;
  final String? avatarUrl;
  final bool host;
  final double size;

  @override
  Widget build(BuildContext context) {
    final avatar = UserAvatar(userId: userId, name: name, imageUrl: avatarUrl, size: size);
    if (!host) return avatar;
    return Semantics(
      label: context.l10n.hostBadge,
      container: true,
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          PositionedDirectional(
            top: -size * 0.3,
            end: -size * 0.14,
            child: LammaEmoji('👑', size: size * 0.52),
          ),
        ],
      ),
    );
  }
}

/// The value a player put on a question; a question mark until it is known.
class ValueBadge extends StatelessWidget {
  const ValueBadge({required this.value, super.key, this.size = 34, this.forfeit = false});

  final int? value;
  final double size;

  /// The value went with no answer: the rules spent it, the player did not play it.
  final bool forfeit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final known = value != null;
    final filled = known && !forfeit;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: filled ? c.saffron : (known ? c.surfaceRaised : null),
        shape: CircleBorder(
          side: known ? BorderSide.none : BorderSide(color: c.outlineStrong, width: 1.5),
        ),
      ),
      child: Text(
        known ? '$value' : '?',
        style: LammaType.statMd.copyWith(color: filled ? c.onSaffron : c.textMuted),
        textDirection: TextDirection.ltr,
      ),
    );
  }
}

/// A small count at the end of a card's title row ("1/2").
class CountChip extends StatelessWidget {
  const CountChip(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.xs),
      decoration: ShapeDecoration(color: c.surfaceRaised, shape: const StadiumBorder()),
      child: Text(
        text,
        style: LammaType.statSm.copyWith(color: c.textSecondary),
        textDirection: TextDirection.ltr,
      ),
    );
  }
}

/// Three dots for a player who has not sent an answer yet. They breathe only
/// when decorative motion is on.
class ThinkingDots extends StatefulWidget {
  const ThinkingDots({super.key});

  @override
  State<ThinkingDots> createState() => _ThinkingDotsState();
}

class _ThinkingDotsState extends State<ThinkingDots> with SingleTickerProviderStateMixin {
  AnimationController? _wave;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.motion.decor) {
      _wave ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
        ..repeat();
    } else {
      _wave?.dispose();
      _wave = null;
    }
  }

  @override
  void dispose() {
    _wave?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.colors.textMuted;
    Widget dot(double opacity) => Container(
      width: 6,
      height: 6,
      margin: const EdgeInsetsDirectional.only(end: 4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: color.a * opacity),
      ),
    );
    final wave = _wave;
    return Semantics(
      label: context.l10n.stillThinking,
      container: true,
      child: SizedBox(
        height: 20,
        child: RepaintBoundary(
          child: wave == null
              ? Row(mainAxisSize: MainAxisSize.min, children: [dot(1), dot(1), dot(1)])
              : AnimatedBuilder(
                  animation: wave,
                  builder: (context, _) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 3; i++)
                        dot(0.3 + 0.7 * _lift((wave.value - i * 0.18) % 1)),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  /// One rise and fall in the first half of the cycle, rest in the second.
  static double _lift(double t) => t < 0.5 ? math.sin(math.pi * t * 2) : 0;
}

/// First, second and third get a medal; everyone after that their place.
class PlaceMedal extends StatelessWidget {
  const PlaceMedal({required this.place, super.key});

  final int place;

  static const _medals = ['🥇', '🥈', '🥉'];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: 34,
      child: Center(
        child: place >= 1 && place <= 3
            ? Semantics(
                label: '$place',
                container: true,
                child: ExcludeSemantics(child: LammaEmoji(_medals[place - 1], size: 30)),
              )
            : Text(
                '$place',
                style: LammaType.statMd.copyWith(color: c.textSecondary),
                textDirection: TextDirection.ltr,
              ),
      ),
    );
  }
}

/// The question as a card: media, prompt, where it sits in the game, and
/// whatever the player does with it ([child]).
class PartyQuestionCard extends StatelessWidget {
  const PartyQuestionCard({
    required this.item,
    required this.total,
    required this.direction,
    super.key,
    this.compact = false,
    this.finale = false,
    this.child,
  });

  final MatchItem item;
  final int total;

  /// The quiz's own direction, whatever the app's.
  final TextDirection direction;
  final bool compact;
  final bool finale;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PromptView(
            prompt: _withPicture(item),
            compact: compact,
            direction: direction,
            mediaUrl: matchMediaUrl(item, matchPictureId(item)),
            mediaCredit: matchPreload(item, matchPictureId(item))?.attribution,
          ),
          const SizedBox(height: LammaSpace.sm),
          Text(
            finale ? l10n.finaleTitle : l10n.questionOf(item.itemIdx + 1, total),
            style: LammaType.statSm.copyWith(color: c.textSecondary),
          ),
          if (child != null) ...[
            const SizedBox(height: LammaSpace.md),
            Directionality(textDirection: direction, child: child!),
          ],
        ],
      ),
    );
  }
}

/// A slide's picture lives on the item, not the prompt: shown as an image prompt.
ItemPrompt _withPicture(MatchItem item) {
  final prompt = item.item.prompt;
  if (prompt.mediaId != null || item.item.mediaId == null) return prompt;
  return prompt.copyWith(kind: PromptKind.image, mediaId: item.item.mediaId);
}

/// The big numeral of a countdown, read off a deadline. Without one it holds
/// the last count it showed.
class SecondsLeft extends StatefulWidget {
  const SecondsLeft({required this.deadline, required this.style, super.key});

  final DateTime? deadline;
  final TextStyle style;

  @override
  State<SecondsLeft> createState() => _SecondsLeftState();
}

class _SecondsLeftState extends State<SecondsLeft> with SingleTickerProviderStateMixin {
  late final _ticker = createTicker((_) => _read());
  final _seconds = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _read();
    _ticker.start();
  }

  void _read() {
    final deadline = widget.deadline;
    if (deadline == null) return;
    final secs = (deadline.difference(DateTime.now()).inMilliseconds / 1000).ceil().clamp(0, 999);
    if (secs != _seconds.value) _seconds.value = secs;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ValueListenableBuilder<int>(
        valueListenable: _seconds,
        builder: (context, secs, _) => AnimatedSwitcher(
          duration: context.motion.structure ? Motion.snappy : Duration.zero,
          transitionBuilder: (child, a) => ScaleTransition(
            scale: Tween<double>(begin: 0.7, end: 1).animate(a),
            child: FadeTransition(opacity: a, child: child),
          ),
          child: Text(
            '$secs',
            key: ValueKey(secs),
            style: widget.style,
            textDirection: TextDirection.ltr,
          ),
        ),
      ),
    );
  }
}

/// Beside a player who left the app while the question was open: the host
/// decides what it means.
class LeftAppMark extends StatelessWidget {
  const LeftAppMark({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(LammaIcons.eyeOff, size: LammaIconSize.sm, color: c.coinText),
        const SizedBox(width: LammaSpace.xs),
        Flexible(
          child: Text(
            context.l10n.leftAppMark,
            style: LammaType.labelMd.copyWith(color: c.coinText),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
