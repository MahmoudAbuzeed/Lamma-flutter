import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/decor/win_show.dart';
import '../../rooms/data/room_controller.dart';
import '../../rooms/presentation/room_dress.dart';
import '../data/match_controller.dart';
import '../domain/match_models.dart';
import 'party/party_format.dart' show placeOf, ranked;

/// Who won [m]: everyone level on the best score, or the side that won a game of two.
/// Nobody while there is no score, or for a draw between two sides.
List<String> winnersOf(LiveMatchState m, {Map<String, int> teams = const {}}) {
  final order = ranked(m.podium?.standings ?? m.standings);
  if (m.aflam != null || m.teamPlay != null) {
    final side = m.aflam != null ? m.aflam!.winnerTeam : m.teamPlay!.leader;
    if (side == null) return const [];
    return [
      for (final s in order)
        if ((s.team ?? teams[s.userId]) == side) s.userId,
    ];
  }
  return [
    for (final s in order)
      if (s.score > 0 && placeOf(order, s) == 1) s.userId,
  ];
}

/// Plays the winner's celebration over everyone's screen, once, as a game ends. In a room
/// dressed for someone's day balloons go up whoever won.
class WinnerShow extends ConsumerWidget {
  const WinnerShow({required this.matchId, required this.roomId, required this.child, super.key});

  final String matchId;
  final String roomId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(matchControllerProvider(matchId).select((m) => m.phaseKind), (was, now) {
      // A phone that comes back to a game already over missed it: it goes from the phase every
      // match is made with straight to the end.
      if (now != MatchPhase.podium || was == null || was == MatchPhase.starting) return;
      final room = ref.read(roomControllerProvider(roomId)).state;
      final wins = dressOf(room).wins;
      final m = ref.read(matchControllerProvider(matchId));
      final show = [for (final id in winnersOf(m, teams: room?.teams ?? const {})) ?wins[id]]
          .firstOrNull;
      final decor = show ?? (room?.occasion == null ? null : WinDecor.balloons);
      if (decor != null) WinShow.play(context, decor, tier: ref.read(deviceTierProvider));
    });
    return child;
  }
}
