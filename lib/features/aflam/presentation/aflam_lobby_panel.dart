import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show PlayDifficulty;

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../call/data/call_controller.dart';
import '../../rooms/data/room_controller.dart';
import '../../rooms/domain/room_models.dart';
import '../../rooms/presentation/party_options.dart';
import '../domain/aflam_models.dart';
import 'aflam_format.dart';
import 'aflam_signals_sheet.dart';

/// What stands between this room and an Aflam game, for the start button and
/// the line under it.
enum AflamBlocker { video, players }

/// Null when an Aflam game can be started here. The server has the last word
/// (`AFLAM_TEAMS` also counts who is connected on each side); this is what
/// the lobby can tell beforehand.
AflamBlocker? aflamBlocker(RoomState state) {
  if (!state.room.settings.videoEnabled) return AflamBlocker.video;
  final here = state.players.where((p) => p.connected).length;
  return here < aflamMinPlayers ? AflamBlocker.players : null;
}

/// The top of the lobby while the room's game is Aflam: what it is, in place
/// of a quiz, and the host's way back to a quiz.
class AflamLobbyHeader extends StatelessWidget {
  const AflamLobbyHeader({required this.isHost, required this.onPickQuiz, super.key});

  final bool isHost;
  final VoidCallback onPickQuiz;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const LammaEmoji('🎬', size: 44),
              const SizedBox(width: LammaSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.aflamTitle,
                      style: LammaType.displaySm.copyWith(color: c.textPrimary),
                    ),
                    Text(
                      l10n.aflamTagline,
                      style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isHost) ...[
            const SizedBox(height: LammaSpace.md),
            LammaButton(
              label: l10n.aflamPlayQuizInstead,
              icon: const Icon(LammaIcons.swap),
              kind: LammaButtonKind.secondary,
              size: LammaButtonSize.md,
              onPressed: onPickQuiz,
            ),
          ],
        ],
      ),
    );
  }
}

/// The host's way into Aflam from a lobby that plays quizzes.
class AflamEntryButton extends StatelessWidget {
  const AflamEntryButton({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => LammaButton(
    label: context.l10n.aflamPlay,
    icon: const LammaEmoji('🎬', size: LammaIconSize.lg),
    kind: LammaButtonKind.secondary,
    onPressed: onPressed,
  );
}

/// Aflam in the lobby's rail of modes, drawn as the quiz modes beside it are.
class AflamModeChip extends StatelessWidget {
  const AflamModeChip({required this.onTap, super.key});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return Squishy(
      onTap: onTap,
      semanticLabel: l10n.aflamPlay,
      child: Container(
        constraints: const BoxConstraints(minWidth: 128, maxWidth: 184),
        padding: const EdgeInsets.all(10),
        decoration: ShapeDecoration(
          color: c.surface,
          shape: LammaShape.squircle(LammaRadius.md, side: BorderSide(color: c.coral)),
          shadows: LammaGlow.paper(context),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const LammaEmoji('🎬', size: LammaIconSize.md),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    l10n.aflamTitle,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: LammaSpace.xs),
            Text(
              l10n.aflamTagline,
              style: LammaType.labelSm.copyWith(color: c.textSecondary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// Everything the lobby shows for an Aflam game: the rules, the camera, the
/// two sides and what the host chose.
class AflamLobbyPanel extends ConsumerWidget {
  const AflamLobbyPanel({
    required this.roomId,
    required this.state,
    required this.myId,
    required this.onPatch,
    super.key,
  });

  final String roomId;
  final RoomState state;
  final String? myId;

  /// The host changes a room setting.
  final ValueChanged<Map<String, dynamic>> onPatch;

  RoomController _room(WidgetRef ref) => ref.read(roomControllerProvider(roomId).notifier);

  Future<void> _team(BuildContext context, WidgetRef ref, int? team, {String? userId}) async {
    final err = await _room(ref).setTeam(team, userId: userId);
    if (err != null && context.mounted) {
      showToast(context, err.message.isEmpty ? err.code : err.message);
    }
  }

  Future<void> _shuffle(BuildContext context, WidgetRef ref) async {
    final err = await _room(ref).shuffleTeams();
    if (err != null && context.mounted) {
      showToast(context, err.message.isEmpty ? err.code : err.message);
    }
  }

  /// Host: where a player sits.
  void _moveSheet(BuildContext context, WidgetRef ref, RoomPlayer player) {
    final l10n = context.l10n;
    final current = state.teams[player.userId];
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
                l10n.aflamMoveTo(player.name),
                style: LammaType.titleLg.copyWith(color: ctx.colors.textPrimary),
              ),
              const SizedBox(height: LammaSpace.md),
              RowGroup(
                children: [
                  for (final team in const <int?>[0, 1, null])
                    if (team != current)
                      LammaListRow(
                        icon: team == null ? LammaIcons.userRemove : LammaIcons.users,
                        title: team == null
                            ? l10n.aflamNoTeam
                            : aflamTeamName(l10n, team, custom: state.teamName(team)),
                        onTap: () {
                          Navigator.pop(ctx);
                          unawaited(_team(context, ref, team, userId: player.userId));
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
    final settings = state.room.settings;
    final isHost = state.iAmHost;
    final iPlay = myId != null && state.players.any((p) => p.userId == myId);
    final myTeam = state.teams[myId];
    final bench = state.side(null);
    final target = settings.nextTargetScore ?? aflamDefaultTarget;
    final seconds = settings.nextActSeconds ?? aflamDefaultActSeconds;

    Widget side(int team) => Expanded(
      child: _Side(
        team: team,
        name: aflamTeamName(l10n, team, custom: state.teamName(team)),
        players: state.side(team),
        myId: myId,
        mine: myTeam == team,
        onJoin: iPlay && myTeam != team ? () => _team(context, ref, team) : null,
        onLeave: iPlay && myTeam == team ? () => _team(context, ref, null) : null,
        onOpen: isHost ? (p) => _moveSheet(context, ref, p) : null,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: LammaSpace.lg),
        GlowCard(
          padding: const EdgeInsets.all(LammaSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.aflamRulesHint, style: LammaType.bodyMd.copyWith(color: c.textPrimary)),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => showAflamSignalsSheet(context),
                  icon: const Icon(LammaIcons.tap, size: LammaIconSize.md),
                  label: Text(l10n.aflamSignals),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: LammaSpace.md),
        if (!settings.videoEnabled)
          _VideoNeeded(
            canTurnOn:
                isHost &&
                !state.room.isPublic &&
                settings.maxPlayers != null &&
                ref.watch(flagProvider(FlagKeys.videoRooms)),
            blocked: state.room.isPublic || settings.maxPlayers == null,
            onTurnOn: () => onPatch({'videoEnabled': true}),
          )
        else
          _CameraCheck(roomId: roomId),
        const SizedBox(height: LammaSpace.lg),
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
                onPressed: () => _shuffle(context, ref),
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
                  onTap: isHost ? () => _moveSheet(context, ref, p) : null,
                ),
            ],
          ),
          const SizedBox(height: LammaSpace.xs),
          Text(l10n.aflamNoTeamHint, style: LammaType.labelMd.copyWith(color: c.textSecondary)),
        ],
        const SizedBox(height: LammaSpace.lg),
        if (isHost) ...[
          PartyOption(
            title: l10n.aflamTargetLabel,
            child: PartySegments<int>(
              values: aflamTargets,
              selected: aflamTargets.contains(target) ? target : aflamDefaultTarget,
              label: (n) => '$n',
              onChanged: (n) => onPatch({'nextTargetScore': n}),
            ),
          ),
          const SizedBox(height: LammaSpace.md),
          PartyOption(
            title: l10n.aflamActTimeLabel,
            child: PartySegments<int>(
              values: aflamActSeconds,
              selected: aflamActSeconds.contains(seconds) ? seconds : aflamDefaultActSeconds,
              label: l10n.secondsShort,
              onChanged: (n) => onPatch({'nextActSeconds': n}),
            ),
          ),
          const SizedBox(height: LammaSpace.md),
          PartyOption(
            title: l10n.aflamTitlesLevel,
            child: DifficultyPicker(
              value: PlayDifficulty.tryParse(settings.nextDifficulty) ?? PlayDifficulty.medium,
              onChanged: (d) => onPatch({'nextDifficulty': d.wire}),
              compact: true,
              showHeader: false,
            ),
          ),
        ] else
          Text(
            l10n.aflamSummary(target, seconds),
            style: LammaType.titleMd.copyWith(color: c.textPrimary),
            textAlign: TextAlign.center,
          ),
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
    required this.myId,
    required this.mine,
    required this.onJoin,
    required this.onLeave,
    required this.onOpen,
  });

  final int team;
  final String name;
  final List<RoomPlayer> players;
  final String? myId;
  final bool mine;
  final VoidCallback? onJoin;
  final VoidCallback? onLeave;

  /// Host: move this player.
  final ValueChanged<RoomPlayer>? onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final color = aflamTeamColor(context, team);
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
          Row(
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
              Text(
                '${players.length}',
                style: LammaType.statMd.copyWith(color: c.textSecondary),
                textDirection: TextDirection.ltr,
              ),
            ],
          ),
          const SizedBox(height: LammaSpace.sm),
          for (final p in players)
            Padding(
              padding: const EdgeInsets.only(bottom: LammaSpace.xs),
              child: _Member(
                player: p,
                isMe: p.userId == myId,
                onTap: onOpen == null ? null : () => onOpen!(p),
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

/// A player's face and name, small.
class _Member extends StatelessWidget {
  const _Member({required this.player, required this.isMe, this.onTap});

  final RoomPlayer player;
  final bool isMe;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Squishy(
      enabled: onTap != null,
      onTap: onTap,
      semanticLabel: player.name,
      child: Opacity(
        opacity: player.connected ? 1 : 0.5,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            UserAvatar(name: player.name, imageUrl: player.avatarUrl, size: 28),
            const SizedBox(width: LammaSpace.sm),
            Flexible(
              child: Text(
                player.name,
                style: LammaType.labelLg.copyWith(color: isMe ? c.saffronText : c.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The room has no video: Aflam cannot start until it has.
class _VideoNeeded extends StatelessWidget {
  const _VideoNeeded({required this.canTurnOn, required this.blocked, required this.onTurnOn});

  /// The host can turn video on from here.
  final bool canTurnOn;

  /// This room can never have video (public, or with no player limit).
  final bool blocked;
  final VoidCallback onTurnOn;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LammaIcons.videoOff, size: LammaIconSize.md, color: c.wrong),
              const SizedBox(width: LammaSpace.sm),
              Expanded(
                child: Text(
                  blocked ? l10n.aflamVideoUnavailable : l10n.aflamNeedVideo,
                  style: LammaType.bodyMd.copyWith(color: c.textPrimary),
                ),
              ),
            ],
          ),
          if (canTurnOn) ...[
            const SizedBox(height: LammaSpace.sm),
            LammaButton(
              label: l10n.aflamTurnOnVideo,
              icon: const Icon(LammaIcons.video),
              size: LammaButtonSize.md,
              onPressed: onTurnOn,
            ),
          ],
        ],
      ),
    );
  }
}

/// My camera before the game: every player goes on stage, so it should be on.
class _CameraCheck extends ConsumerWidget {
  const _CameraCheck({required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    if (!ref.watch(flagProvider(FlagKeys.voiceCalls))) return const SizedBox.shrink();
    final call = ref.watch(
      callControllerProvider(roomId).select((s) => (s.status, s.camOn, s.videoAllowed)),
    );
    if (call.$1 == CallStatus.unavailable) return const SizedBox.shrink();
    final connected = call.$1 == CallStatus.connected;
    final ready = connected && call.$2;
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                ready ? LammaIcons.checkCircle : LammaIcons.video,
                size: LammaIconSize.lg,
                color: ready ? c.correct : c.textSecondary,
              ),
              const SizedBox(width: LammaSpace.md),
              Expanded(
                child: Text(
                  ready ? l10n.aflamCameraReady : l10n.aflamCameraHint,
                  style: LammaType.bodyMd.copyWith(color: c.textPrimary),
                ),
              ),
            ],
          ),
          // Under the line, not beside it: on a narrow phone the two do not fit.
          if (!ready && (!connected || call.$3)) ...[
            const SizedBox(height: LammaSpace.sm),
            LammaButton(
              label: connected ? l10n.aflamCameraOn : l10n.aflamCameraJoin,
              icon: const Icon(LammaIcons.video),
              size: LammaButtonSize.md,
              loading: call.$1 == CallStatus.connecting,
              onPressed: () => ref.read(callControllerProvider(roomId).notifier).ensureCamera(),
            ),
          ],
        ],
      ),
    );
  }
}
