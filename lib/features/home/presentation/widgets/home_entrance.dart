import 'package:flutter/material.dart';

import '../../../../shared/motion/motion.dart';

/// Where the sections of a side of Home come in from.
enum HomeEntranceFrom {
  /// Home opening: sections rise into place.
  below,

  /// The switch moved to the side at the start edge (Solo): sections come from there.
  start,

  /// The switch moved to the side at the end edge (Party).
  end,
}

/// Says how the sections of the side under it arrive, and for how long that still applies.
/// A section built while [window] runs is dealt in with the others; one built later (data
/// that came late, a section scrolled to) just appears.
class HomeEntrance extends InheritedWidget {
  const HomeEntrance({required this.from, required this.window, required super.child, super.key});

  final HomeEntranceFrom from;

  /// Runs from the moment a side starts to show.
  final Animation<double> window;

  static HomeEntrance? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<HomeEntrance>();

  // Read once by each section when it is first built, never depended on.
  @override
  bool updateShouldNotify(HomeEntrance oldWidget) => false;
}

/// One section of a side of Home. Sections are dealt in order of [index]: up from below
/// when Home opens, from the side the switch moved to after a flip.
class HomeEntry extends StatefulWidget {
  const HomeEntry({required this.index, required this.child, super.key, this.edgeToEdge = false});

  final int index;
  final Widget child;

  /// A band with its own background from one edge of the page to the other: it fades in
  /// where it stands, since a step sideways would bare the page beside it.
  final bool edgeToEdge;

  /// A full-width section travels this share of its width.
  static const double sideSlide = 0.06;

  @override
  State<HomeEntry> createState() => _HomeEntryState();
}

class _HomeEntryState extends State<HomeEntry> {
  /// Decided at the first build and kept, so the tree under it never changes shape.
  HomeEntranceFrom? _from;
  bool _decided = false;

  @override
  Widget build(BuildContext context) {
    if (!_decided) {
      _decided = true;
      final entrance = HomeEntrance.maybeOf(context);
      if (entrance != null && entrance.window.isAnimating) _from = entrance.from;
    }
    final from = _from;
    if (from == null) return widget.child;
    if (from == HomeEntranceFrom.below) return StaggerIn(index: widget.index, child: widget.child);
    final fromRight =
        (from == HomeEntranceFrom.end) == (Directionality.of(context) == TextDirection.ltr);
    return StaggerIn(
      index: widget.index,
      horizontal: true,
      slide: widget.edgeToEdge ? 0 : (fromRight ? HomeEntry.sideSlide : -HomeEntry.sideSlide),
      child: widget.child,
    );
  }
}
