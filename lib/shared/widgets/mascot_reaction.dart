import 'dart:async';

import 'package:flutter/material.dart';

import 'mascot.dart';

/// Asks a [MascotReaction] to show a mood for a moment; call [react] on an event.
class MascotReactionController extends ChangeNotifier {
  MascotMood? _mood;
  Duration? _hold;

  MascotMood? get mood => _mood;
  Duration? get hold => _hold;

  void react(MascotMood mood, {Duration? hold}) {
    _mood = mood;
    _hold = hold;
    notifyListeners();
  }
}

/// Nour resting in [base], briefly switching to a reaction mood (from [initial] on mount or
/// [controller] later) and animating only while the reaction lasts, so a static mascot stays
/// free of tickers the rest of the time.
class MascotReaction extends StatefulWidget {
  const MascotReaction({
    required this.base,
    super.key,
    this.controller,
    this.initial,
    this.hold = const Duration(milliseconds: 1600),
    this.size = 120,
    this.costume = MascotCostume.none,
    this.animate = true,
  });

  final MascotMood base;
  final MascotReactionController? controller;
  final MascotMood? initial;
  final Duration hold;
  final double size;
  final MascotCostume costume;
  final bool animate;

  @override
  State<MascotReaction> createState() => _MascotReactionState();
}

class _MascotReactionState extends State<MascotReaction> {
  MascotMood? _current;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onReact);
    final initial = widget.initial;
    if (initial != null) {
      _current = initial;
      _arm(widget.hold);
    }
  }

  @override
  void didUpdateWidget(MascotReaction oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onReact);
      widget.controller?.addListener(_onReact);
    }
  }

  void _onReact() {
    final mood = widget.controller?.mood;
    if (mood == null || !mounted) return;
    setState(() => _current = mood);
    _arm(widget.controller?.hold ?? widget.hold);
  }

  void _arm(Duration hold) {
    _timer?.cancel();
    _timer = Timer(hold, () {
      if (mounted) setState(() => _current = null);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.controller?.removeListener(_onReact);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Mascot(
    mood: _current ?? widget.base,
    size: widget.size,
    costume: widget.costume,
    animate: widget.animate || _current != null,
  );
}
