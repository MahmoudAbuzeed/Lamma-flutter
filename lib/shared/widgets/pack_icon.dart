import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../motion/motion.dart';

/// The animated line icon of a pack or a category, one file each under assets/lottie/packs/
/// (fetched by `tool/pack_icons/fetch_pack_icons.py`). [rest] is the point of the animation
/// where the drawing is whole: most draw themselves in, and some wipe themselves out again.
enum PackIcon {
  sports(0.8),
  geography(0.58),
  music(0.9),
  movies(0.5),
  television(1),
  history(0.6),
  literature(1),
  language(0.95),
  science(0.45),
  gaming(1),
  entertainment(1),
  religion(1),
  food(1),
  holidays(1),
  puzzle(0.97),
  knowledge(0.95),
  bulb(0.7),
  search(0.9),
  microphone(0.95),
  chat(0.95),
  retro(0.4),
  rocket(1),
  trophy(0.95),
  camera(0.95),
  smile(0.68, from: 0.38);

  const PackIcon(this.rest, {this.from = 0});

  final double rest;

  /// Where the part worth playing starts.
  final double from;

  String get asset => 'assets/lottie/packs/$name.json';

  /// The icon of a category; [knowledge] for none and for one added after this build.
  static PackIcon ofCategory(String? slug) => switch (slug) {
    'sports' => sports,
    'geography' => geography,
    'music' => music,
    'movies' => movies,
    'television' => television,
    'history' => history,
    'literature' => literature,
    'language' => language,
    'science' => science,
    'gaming' => gaming,
    'entertainment' => entertainment,
    'religion' => religion,
    'food' => food,
    'holidays' => holidays,
    'just-for-fun' => puzzle,
    _ => knowledge,
  };

  /// The icon of one of Lamma's own packs that says more than its category's, by the
  /// catalogue name in its `catalog:` tag; null for every other pack.
  static PackIcon? ofCatalogue(String name) => switch (name) {
    'why-is-that' || 'mind-tricks' => bulb,
    'unbelievable-but-true' || 'topic-strange-facts' || 'heists-and-mysteries' => search,
    'stars-and-nicknames' || 'korean-wave' => microphone,
    'say-it-in-egyptian' => chat,
    'nineties-kids' => retro,
    'emoji-riddles' || 'films-by-emoji' || 'arabic-films-emoji' || 'trends-and-memes' => smile,
    'topic-egyptian-cinema' || 'egyptian-film-quotes' => camera,
    'topic-space' || 'space-quiz' || 'msa-space' || 'en-space' => rocket,
    'topic-world-cup' || 'topic-euro-copa' || 'en-football' || 'tv-game-shows' => trophy,
    'topic-quran' => literature,
    'topic-ramadan-feasts' || 'ramadan-and-eid' || 'ramadan-series' => religion,
    _ => null,
  };
}

/// How often a [PackIconView] plays.
enum PackIconPlay {
  /// The whole drawing, still.
  never,

  /// Once, when it appears: rows of a list, tiles of a grid.
  once,

  /// Again after every pause: a cover large enough to be looked at.
  replay,
}

/// Draws [icon] in [color]. It holds the whole drawing between plays, and owns no ticker
/// where the motion scale allows no decoration.
class PackIconView extends StatefulWidget {
  const PackIconView(
    this.icon, {
    required this.color,
    super.key,
    this.size = 40,
    this.play = PackIconPlay.once,
  });

  final PackIcon icon;
  final Color color;
  final double size;
  final PackIconPlay play;

  @override
  State<PackIconView> createState() => _PackIconViewState();
}

class _PackIconViewState extends State<PackIconView> with TickerProviderStateMixin {
  AnimationController? _ctrl;
  Timer? _pause;

  static const _pauseFor = Duration(seconds: 5);

  @override
  void didUpdateWidget(PackIconView old) {
    super.didUpdateWidget(old);
    if (old.icon != widget.icon || old.play != widget.play) _stop();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _stop() {
    _pause?.cancel();
    _pause = null;
    _ctrl?.dispose();
    _ctrl = null;
  }

  void _start(LottieComposition composition) {
    if (!mounted || _ctrl != null || widget.play == PackIconPlay.never) return;
    if (!context.motion.decor) return;
    // The files run from one second to six; near two reads as one calm gesture.
    final ms = (composition.duration.inMilliseconds * (widget.icon.rest - widget.icon.from)).clamp(
      1400,
      2600,
    );
    final ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: ms.round()),
    );
    if (widget.play == PackIconPlay.replay) {
      ctrl.addStatusListener((status) {
        if (status != AnimationStatus.completed) return;
        _pause = Timer(_pauseFor, () => ctrl.forward(from: 0));
      });
    }
    setState(() => _ctrl = ctrl);
    ctrl.forward();
  }

  @override
  Widget build(BuildContext context) {
    final rest = widget.icon.rest;
    final ctrl = context.motion.decor ? _ctrl : null;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: Lottie.asset(
          widget.icon.asset,
          key: ValueKey(widget.icon),
          controller: ctrl == null
              ? AlwaysStoppedAnimation(rest)
              : ctrl.drive(Tween<double>(begin: widget.icon.from, end: rest)),
          onLoaded: _start,
          width: widget.size,
          height: widget.size,
          backgroundLoading: true,
          delegates: LottieDelegates(
            values: [
              ValueDelegate.colorFilter(const [
                '**',
              ], value: ColorFilter.mode(widget.color, BlendMode.srcIn)),
            ],
          ),
          errorBuilder: (_, _, _) => SizedBox.square(dimension: widget.size),
        ),
      ),
    );
  }
}
