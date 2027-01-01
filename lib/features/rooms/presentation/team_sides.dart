import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/socket/ack.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/room_controller.dart';
import '../domain/room_models.dart';
import 'pinned_rooms.dart' show showRoomNameSheet;
import 'team_look.dart';

/// The longest name the server takes for a side.
const int teamNameMax = 24;

/// The lobby's two sides for a game played in two teams: who sits where, the ways onto and
/// off a side, and for the host a shuffle and moving anyone. With [captains] each side also
/// has a name of its own and a captain, whom the armband can be taken from by that captain
/// and by the host.
class TeamSides extends ConsumerWidget {
  const TeamSides({
    required this.roomId,
    required this.state,
    required this.myId,
    super.key,
    this.captains = false,
  });

  final String roomId;
  final RoomState state;
  final String? myId;
  final bool captains;

  RoomController _room(WidgetRef ref) => ref.read(roomControllerProvider(roomId).notifier);

  Future<void> _say(
    BuildContext context,
    Future<AckErr<Map<String, dynamic>>?> Function() action,
  ) async {
    final err = await action();
    if (err != null && context.mounted) {
      showToast(context, err.message.isEmpty ? err.code : err.message);
    }
  }

  Future<void> _team(BuildContext context, WidgetRef ref, int? team, {String? userId}) =>
      _say(context, () => _room(ref).setTeam(team, userId: userId));

  /// Whether I may name [team] and hand its armband over.
  bool _runs(int team) => captains && (state.iAmHost || state.captainOf(team) == myId);

  Future<void> _rename(BuildContext context, WidgetRef ref, int team) async {
    final name = await showRoomNameSheet(
      context,
      title: context.l10n.nameTheTeam,
      label: context.l10n.nameTheTeam,
      action: context.l10n.save,
      initial: state.teamName(team) ?? '',
      maxLength: teamNameMax,
    );
    if (name == null || !context.mounted) return;
    await _say(context, () => _room(ref).editTeam(team, name: name));
  }

  /// What can be done about [player]: a side to move to (the host), the armband (whoever
  /// runs their side).
  void _playerSheet(BuildContext context, WidgetRef ref, RoomPlayer player) {
    final l10n = context.l10n;
    final current = state.teams[player.userId];
    final armband = current != null && _runs(current) && state.captainOf(current) != player.userId;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(LammaSpace.gutter),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                state.iAmHost ? l10n.aflamMoveTo(player.name) : player.name,
                style: LammaType.titleLg.copyWith(color: ctx.colors.textPrimary),
              ),
              const SizedBox(height: LammaSpace.md),
              RowGroup(
                children: [
                  if (state.iAmHost)
                    for (final team in const <int?>[0, 1, null])
                      if (team != current)
                        LammaListRow(
                          icon: team == null ? LammaIcons.userRemove : LammaIcons.users,
                          title: team == null
                              ? l10n.aflamNoTeam
                              : teamLabel(l10n, team, custom: state.teamName(team)),
                          onTap: () {
                            Navigator.pop(ctx);
                            unawaited(_team(context, ref, team, userId: player.userId));
                          },
                        ),
                  if (armband)
                    LammaListRow(
                      icon: LammaIcons.starFilled,
                      title: l10n.makeCaptain(player.name),
                      onTap: () {
                        Navigator.pop(ctx);
                        unawaited(
                          _say(
                            context,
                            () => _room(ref).editTeam(current, captainId: player.userId),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final isHost = state.iAmHost;
    final iPlay = myId != null && state.players.any((p) => p.userId == myId);
    final myTeam = state.teams[myId];
    final bench = state.side(null);

    Widget side(int team) => Expanded(
      child: _Side(
        team: team,
        name: teamLabel(l10n, team, custom: state.teamName(team)),
        players: state.side(team),
        captainId: captains ? state.captainOf(team) : null,
        myId: myId,
        mine: myTeam == team,
        onRename: _runs(team) && state.side(team).isNotEmpty
            ? () => _rename(context, ref, team)
            : null,
        onJoin: iPlay && myTeam != team ? () => _team(context, ref, team) : null,
        onLeave: iPlay && myTeam == team ? () => _team(context, ref, null) : null,
        onOpen: (p) => isHost || (_runs(team) && p.userId != myId)
            ? () => _playerSheet(context, ref, p)
            : null,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.aflamTeamsTitle,
                style: LammaType.titleLg.copyWith(color: c.textPrimary),
              ),
            ),
            if (isHost)
              TextButton.icon(
                onPressed: () => _say(context, _room(ref).shuffleTeams),
                icon: const Icon(LammaIcons.shuffle, size: LammaIconSize.md),
                label: Text(l10n.aflamShuffleTeams),
              ),
          ],
        ),
        const SizedBox(height: LammaSpace.sm),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              side(0),
              const SizedBox(width: LammaSpace.sm),
              side(1),
            ],
          ),
        ),
        if (captains) ...[
          const SizedBox(height: LammaSpace.sm),
          Row(
            children: [
              Icon(LammaIcons.starFilled, size: LammaIconSize.sm, color: c.coin),
              const SizedBox(width: LammaSpace.xs),
              Expanded(
                child: Text(
                  l10n.teamsStarHint,
                  style: LammaType.labelMd.copyWith(color: c.textSecondary),
                ),
              ),
            ],
          ),
        ],
        if (bench.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.md),
          Text(l10n.aflamNoTeam, style: LammaType.titleMd.copyWith(color: c.textPrimary)),
          const SizedBox(height: LammaSpace.xs),
          Wrap(
            spacing: LammaSpace.sm,
            runSpacing: LammaSpace.sm,
            children: [
              for (final p in bench)
                _Member(
                  player: p,
                  isMe: p.userId == myId,
                  onTap: isHost ? () => _playerSheet(context, ref, p) : null,
                ),
            ],
          ),
          const SizedBox(height: LammaSpace.xs),
          Text(l10n.aflamNoTeamHint, style: LammaType.labelMd.copyWith(color: c.textSecondary)),
        ],
      ],
    );
  }
}

/// One side: its colour and name, who sits on it, and the way onto or off it.
class _Side extends StatelessWidget {
  const _Side({
    required this.team,
    required this.name,
    required this.players,
    required this.captainId,
    required this.myId,
    required this.mine,
    required this.onRename,
    required this.onJoin,
    required this.onLeave,
    required this.onOpen,
  });

  final int team;
  final String name;
  final List<RoomPlayer> players;

  /// Null in a game with no captains.
  final String? captainId;
  final String? myId;
  final bool mine;
  final VoidCallback? onRename;
  final VoidCallback? onJoin;
  final VoidCallback? onLeave;

  /// What a tap on a player does, null for nothing.
  final VoidCallback? Function(RoomPlayer player) onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final color = teamColor(context, team);
    return Container(
      padding: const EdgeInsets.all(LammaSpace.md),
      decoration: ShapeDecoration(
        color: c.surface,
        shape: LammaShape.squircle(
          LammaRadius.lg + context.feel.radiusBoost,
          side: BorderSide(color: mine ? color : c.hairline, width: mine ? 2 : 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Squishy(
            enabled: onRename != null,
            onTap: onRename,
            semanticLabel: onRename == null ? name : '$name. ${l10n.nameTheTeam}',
            child: Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: LammaSpace.sm),
                Expanded(
                  child: Text(
                    name,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (onRename != null) ...[
                  Icon(LammaIcons.edit, size: LammaIconSize.sm, color: c.textSecondary),
                  const SizedBox(width: LammaSpace.xs),
                ],
                Text(
                  '${players.length}',
                  style: LammaType.statMd.copyWith(color: c.textSecondary),
                  textDirection: TextDirection.ltr,
                ),
              ],
            ),
          ),
          const SizedBox(height: LammaSpace.sm),
          for (final p in players)
            Padding(
              padding: const EdgeInsets.only(bottom: LammaSpace.xs),
              child: _Member(
                player: p,
                isMe: p.userId == myId,
                captain: p.userId == captainId,
                onTap: onOpen(p),
              ),
            ),
          const Spacer(),
          if (onJoin != null)
            LammaButton(
              label: l10n.aflamJoinTeam,
              kind: LammaButtonKind.secondary,
              size: LammaButtonSize.md,
              onPressed: onJoin,
            )
          else if (onLeave != null)
            TextButton(onPressed: onLeave, child: Text(l10n.aflamLeaveTeam)),
        ],
      ),
    );
  }
}

/// A player's face and name, small, with a star for a captain.
class _Member extends StatelessWidget {
  const _Member({required this.player, required this.isMe, this.captain = false, this.onTap});

  final RoomPlayer player;
  final bool isMe;
  final bool captain;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Squishy(
      enabled: onTap != null,
      onTap: onTap,
      semanticLabel: captain ? '${player.name}, ${context.l10n.captain}' : player.name,
      child: Opacity(
        opacity: player.connected ? 1 : 0.5,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            UserAvatar(
              userId: player.userId,
              name: player.name,
              imageUrl: player.avatarUrl,
              size: 28,
            ),
            const SizedBox(width: LammaSpace.sm),
            Flexible(
              child: Text(
                player.name,
                style: LammaType.labelLg.copyWith(color: isMe ? c.saffronText : c.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (captain) ...[
              const SizedBox(width: LammaSpace.xs),
              Icon(LammaIcons.starFilled, size: LammaIconSize.sm, color: c.coin),
            ],
          ],
        ),
      ),
    );
  }
}
