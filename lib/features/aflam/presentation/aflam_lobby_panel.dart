import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show PlayDifficulty;

import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../call/data/call_controller.dart';
import '../../rooms/domain/room_models.dart';
import '../../rooms/presentation/party_options.dart';
import '../../rooms/presentation/team_sides.dart';
import '../domain/aflam_models.dart';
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
/// of a quiz. Aflam is a pack of its own, so there is no quiz to switch to.
class AflamLobbyHeader extends StatelessWidget {
  const AflamLobbyHeader({super.key});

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
        ],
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final settings = state.room.settings;
    final isHost = state.iAmHost;
    final target = settings.nextTargetScore ?? aflamDefaultTarget;
    final seconds = settings.nextActSeconds ?? aflamDefaultActSeconds;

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
        TeamSides(roomId: roomId, state: state, myId: myId),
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
