import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'avatar_frame.dart';
import 'table_top.dart';
import 'win_show.dart';

/// What the people of a room have on, by user id, and what the room is laid on.
@immutable
class RoomDress {
  const RoomDress({this.frames = const {}, this.wins = const {}, this.table});

  final Map<String, AvatarFrame> frames;
  final Map<String, WinDecor> wins;
  final TableDecor? table;

  @override
  bool operator ==(Object other) =>
      other is RoomDress &&
      other.table == table &&
      mapEquals(other.frames, frames) &&
      mapEquals(other.wins, wins);

  @override
  int get hashCode =>
      Object.hash(table, Object.hashAllUnordered(frames.keys), Object.hashAllUnordered(wins.keys));
}

/// Dresses everything under it: a `UserAvatar` that says whose it is wears that player's
/// frame, and a `LammaScaffold` is laid on the table.
class DecorScope extends InheritedWidget {
  const DecorScope({required this.dress, required super.child, super.key});

  final RoomDress dress;

  static RoomDress? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DecorScope>()?.dress;

  @override
  bool updateShouldNotify(DecorScope oldWidget) => oldWidget.dress != dress;
}
