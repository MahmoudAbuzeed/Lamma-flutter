import 'package:flutter/widgets.dart';

/// Anchors on the play screen that flying sprites land on; created once per play screen.
class PlayKeys extends InheritedWidget {
  const PlayKeys({required this.scorePill, required super.child, super.key});

  final GlobalKey scorePill;

  /// No dependency is registered: callers read this from tap callbacks, not builds.
  static PlayKeys? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PlayKeys>();

  @override
  bool updateShouldNotify(PlayKeys oldWidget) => oldWidget.scorePill != scorePill;
}
