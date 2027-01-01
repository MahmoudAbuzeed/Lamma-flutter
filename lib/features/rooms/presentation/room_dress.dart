import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../shared/decor/avatar_frame.dart';
import '../../../shared/decor/decor_scope.dart';
import '../../../shared/decor/table_top.dart';
import '../../../shared/decor/win_show.dart';
import '../data/room_controller.dart';
import '../domain/room_models.dart';

/// What the people in [room] have on, as the server says it.
RoomDress dressOf(RoomState? room) {
  if (room == null) return const RoomDress();
  final everyone = [...room.players, ...room.spectators];
  return RoomDress(
    frames: {for (final p in everyone) p.userId: ?AvatarFrame.of(p.frame)},
    wins: {for (final p in everyone) p.userId: ?WinDecor.of(p.celebration)},
    table: TableDecor.of(room.table),
  );
}

/// Dresses a screen of [roomId]: the players' frames and the host's table.
class RoomDressScope extends ConsumerWidget {
  const RoomDressScope({required this.roomId, required this.child, super.key});

  final String roomId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => DecorScope(
    dress: ref.watch(roomControllerProvider(roomId).select((r) => dressOf(r.state))),
    child: child,
  );
}
