import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../social/data/social_repository.dart';
import '../data/call_controller.dart';

/// Whether [CallBar] has anything to show for this room: the server has calls,
/// and has not just said it has none.
bool callOffered(WidgetRef ref, String roomId) =>
    ref.watch(flagProvider(FlagKeys.voiceCalls)) &&
    ref.watch(callControllerProvider(roomId).select((s) => s.status != CallStatus.unavailable));

/// Join button, then mic / camera toggles, who is in the call and the way out
/// of it. Renders nothing when LiveKit is off for this server or flag.
///
/// Every screen of a room carries it, in every phase of a match and with the
/// keyboard up, so it is also what tells the player about their call (a
/// blocked mic, a dropped connection).
class CallBar extends ConsumerWidget {
  const CallBar({required this.roomId, super.key, this.compact = false});

  final String roomId;

  /// The buttons alone, for a narrow place such as a header.
  final bool compact;

  void _listen(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final provider = callControllerProvider(roomId);
    // The lobby stays mounted under a match: only the screen on top speaks.
    bool onTop() => ModalRoute.of(context)?.isCurrent ?? true;
    ref
      ..listen(provider.select((s) => s.noticeSeq), (_, _) {
        if (!onTop()) return;
        final text = switch (ref.read(provider).notice) {
          CallNotice.micBlocked => l10n.micBlocked,
          CallNotice.cameraBlocked => l10n.cameraBlocked,
          CallNotice.removed => l10n.callRemoved,
          CallNotice.dropped => l10n.callDropped,
          CallNotice.unavailable => l10n.callsUnavailable,
          null => null,
        };
        if (text != null) showToast(context, text);
      })
      ..listen(provider.select((s) => s.status), (_, next) {
        // The full bar writes it beside the button; here there is no room for it.
        if (compact && next == CallStatus.failed && onTop()) showToast(context, l10n.callFailed);
      });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    _listen(context, ref);
    final c = context.colors;
    final l10n = context.l10n;
    final provider = callControllerProvider(roomId);
    if (!callOffered(ref, roomId)) return const SizedBox.shrink();
    final status = ref.watch(provider.select((s) => s.status));
    final n = ref.read(provider.notifier);
    if (status == CallStatus.off || status == CallStatus.failed) {
      final join = LammaButton(
        label: l10n.joinVoice,
        icon: const Icon(LammaIcons.headset),
        kind: LammaButtonKind.secondary,
        size: LammaButtonSize.md,
        expand: false,
        onPressed: n.connect,
      );
      if (compact) return Align(alignment: AlignmentDirectional.centerStart, child: join);
      return Row(
        children: [
          join,
          if (status == CallStatus.failed) ...[
            const SizedBox(width: LammaSpace.sm),
            Flexible(
              child: Text(
                l10n.callFailed,
                style: LammaType.labelMd.copyWith(color: c.textSecondary),
              ),
            ),
          ],
        ],
      );
    }
    final call = ref.watch(
      provider.select((s) => (s.micOn, s.camOn, s.canPublish, s.videoAllowed, s.reconnecting)),
    );
    final micAllowed = ref.watch(provider.select((s) => s.micAllowed));
    Widget toggle({
      required bool on,
      required IconData onIcon,
      required IconData offIcon,
      required String tooltip,
      VoidCallback? onTap,
    }) => Tooltip(
      message: tooltip,
      child: Squishy(
        onTap: onTap,
        enabled: onTap != null,
        semanticLabel: tooltip,
        child: Container(
          width: 44,
          height: 44,
          decoration: ShapeDecoration(
            color: on ? c.saffron : c.surfaceRaised,
            shape: const CircleBorder(),
          ),
          child: Icon(
            on ? onIcon : offIcon,
            color: on ? c.onSaffron : c.textSecondary,
            size: LammaIconSize.md,
          ),
        ),
      ),
    );
    return RepaintBoundary(
      child: Row(
        children: [
          toggle(
            on: call.$1,
            onIcon: LammaIcons.mic,
            offIcon: LammaIcons.micOff,
            tooltip: l10n.mic,
            onTap: call.$3 && micAllowed ? n.toggleMic : null,
          ),
          const SizedBox(width: LammaSpace.sm),
          if (call.$4)
            toggle(
              on: call.$2,
              onIcon: LammaIcons.video,
              offIcon: LammaIcons.videoOff,
              tooltip: l10n.camera,
              onTap: call.$3 ? n.toggleCam : null,
            ),
          if (compact)
            const Spacer()
          else ...[
            const SizedBox(width: LammaSpace.md),
            Expanded(child: _CallFaces(roomId: roomId)),
          ],
          if (status == CallStatus.connecting || call.$5)
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          IconButton(
            tooltip: l10n.leaveCall,
            onPressed: n.disconnect,
            icon: Icon(LammaIcons.callEnd, color: c.wrong),
          ),
        ],
      ),
    );
  }
}

/// Who is in the call, in one scrolling line.
class _CallFaces extends ConsumerWidget {
  const _CallFaces({required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = ref.watch(
      callControllerProvider(roomId).select(
        (s) => [for (final p in s.participants) '${p.identity}\u0000${p.name}'].join('\u0001'),
      ),
    );
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final id in ids.isEmpty ? const <String>[] : ids.split('\u0001'))
            Padding(
              padding: const EdgeInsetsDirectional.only(end: LammaSpace.sm - 2),
              child: _CallAvatar(
                roomId: roomId,
                identity: id.split('\u0000').first,
                name: id.split('\u0000').last,
              ),
            ),
        ],
      ),
    );
  }
}

class _CallAvatar extends ConsumerWidget {
  const _CallAvatar({required this.roomId, required this.identity, required this.name});

  final String roomId;
  final String identity;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final speaking = ref.watch(
      callControllerProvider(roomId).select((s) => s.isSpeaking(identity)),
    );
    return AnimatedContainer(
      duration: context.motion.structure ? Motion.fast : Duration.zero,
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.surfaceRaised,
        border: Border.all(color: speaking ? c.correct : c.outline, width: speaking ? 2.5 : 1),
      ),
      alignment: Alignment.center,
      child: Text(
        name.isEmpty ? '?' : name.characters.first,
        style: LammaType.labelMd.copyWith(color: c.textPrimary),
      ),
    );
  }
}

/// A speaking ring around [child] while [userId] talks in the room's call.
class SpeakingRing extends ConsumerWidget {
  const SpeakingRing({required this.roomId, required this.userId, required this.child, super.key});

  final String roomId;
  final String userId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final speaking = ref.watch(callControllerProvider(roomId).select((s) => s.isSpeaking(userId)));
    return AnimatedContainer(
      duration: context.motion.structure ? Motion.fast : Duration.zero,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: speaking ? c.correct : Colors.transparent, width: 2.5),
      ),
      child: child,
    );
  }
}

/// Video tiles of every participant with a camera on. While a question is
/// open ([compact]) it keeps at most three small tiles, local first.
class VideoStrip extends ConsumerWidget {
  const VideoStrip({
    required this.roomId,
    super.key,
    this.compact = false,
    this.onParticipantTap,
    this.exceptUserId,
  });

  final String roomId;
  final bool compact;

  /// Someone whose camera is drawn elsewhere on the screen (the player on stage).
  final String? exceptUserId;

  /// A tap on someone else's tile, with their user id: the room opens what it
  /// offers for that player (report, block, the host's actions).
  final ValueChanged<String>? onParticipantTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(
      callControllerProvider(roomId).select((s) => (s.status, s.videoSignature)),
    );
    final blocked = ref.watch(blockedIdsProvider);
    final room = ref.read(callControllerProvider(roomId).notifier).room;
    if (room == null || view.$1 != CallStatus.connected) return const SizedBox.shrink();
    // (name, track, user id of someone else, null for me)
    final tracks = <(String, lk.VideoTrack, String?)>[];
    final local = room.localParticipant;
    if (local != null && local.identity != exceptUserId) {
      for (final pub in local.videoTrackPublications) {
        if (pub.track != null && !pub.muted) tracks.add((local.name, pub.track!, null));
      }
    }
    for (final p in room.remoteParticipants.values) {
      if (blocked.contains(p.identity) || p.identity == exceptUserId) continue;
      for (final pub in p.videoTrackPublications) {
        if (pub.track != null && !pub.muted && pub.subscribed) {
          tracks.add((p.name, pub.track!, p.identity));
        }
      }
    }
    if (tracks.isEmpty) return const SizedBox.shrink();
    final shown = compact ? tracks.take(3).toList() : tracks;
    final size = compact ? 64.0 : 110.0;
    final scrim = Theme.of(context).colorScheme.scrim;
    return RepaintBoundary(
      child: SizedBox(
        height: size,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md),
          itemCount: shown.length,
          separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.sm),
          itemBuilder: (context, i) => _TileTap(
            key: ValueKey(shown[i].$2.sid),
            label: shown[i].$1,
            onTap: switch ((shown[i].$3, onParticipantTap)) {
              (final String id, final ValueChanged<String> tap) => () => tap(id),
              _ => null,
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(LammaRadius.md),
              child: SizedBox(
                width: size * 1.3,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Fills the tile: a letterboxed picture would leave the name on the page.
                    lk.VideoTrackRenderer(shown[i].$2, fit: lk.VideoViewFit.cover),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.center,
                            end: Alignment.bottomCenter,
                            colors: [scrim.withValues(alpha: 0), scrim],
                          ),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      start: LammaSpace.sm - 2,
                      end: LammaSpace.sm - 2,
                      bottom: LammaSpace.xs,
                      child: Text(
                        shown[i].$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        // Over video in either theme, so the pane ink rather than a text token.
                        style: LammaType.labelSm.copyWith(color: LammaPanes.cream),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Someone else's video tile, tappable when the room handles it.
class _TileTap extends StatelessWidget {
  const _TileTap({required this.label, required this.onTap, required this.child, super.key});

  final String label;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => onTap == null
      ? child
      : Semantics(
          button: true,
          label: label,
          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: child),
        );
}
