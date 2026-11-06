import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../rooms/data/room_controller.dart';
import '../data/call_controller.dart';

/// Mic / camera toggles and the speaking ring; hidden when LiveKit is off.
class CallBar extends ConsumerWidget {
  const CallBar({required this.roomId, super.key});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final call = ref.watch(callControllerProvider(roomId));
    final n = ref.read(callControllerProvider(roomId).notifier);
    if (call.status == CallStatus.unavailable) return const SizedBox.shrink();
    if (call.status == CallStatus.off || call.status == CallStatus.failed) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: n.connect,
          icon: const Icon(Icons.headset_mic_rounded),
          label: const Text('🎙️'),
        ),
      );
    }
    void mirror() => ref
        .read(roomControllerProvider(roomId).notifier)
        .sendMediaState(mic: call.micOn, cam: call.camOn);
    Widget toggle(bool on, IconData onIcon, IconData offIcon, VoidCallback? onTap) => Squishy(
      onTap: onTap,
      enabled: onTap != null,
      child: Container(
        width: 44,
        height: 44,
        decoration: ShapeDecoration(
          color: on ? c.saffron : c.surfaceRaised,
          shape: const CircleBorder(),
        ),
        child: Icon(on ? onIcon : offIcon, color: on ? c.onSaffron : c.textSecondary, size: 22),
      ),
    );
    return Row(
      children: [
        toggle(
          call.micOn,
          Icons.mic_rounded,
          Icons.mic_off_rounded,
          call.canPublish
              ? () async {
                  await n.toggleMic();
                  mirror();
                }
              : null,
        ),
        const SizedBox(width: 8),
        if (call.videoAllowed)
          toggle(call.camOn, Icons.videocam_rounded, Icons.videocam_off_rounded, () async {
            await n.toggleCam();
            mirror();
          }),
        const SizedBox(width: 12),
        Expanded(
          child: SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final p in call.participants)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: AnimatedContainer(
                      duration: Motion.fast,
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.surfaceRaised,
                        border: Border.all(
                          color: p.speaking ? c.correct : c.outline,
                          width: p.speaking ? 2.5 : 1,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        p.name.isEmpty ? '?' : p.name.characters.first,
                        style: LammaType.labelMd.copyWith(color: c.textPrimary),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (call.status == CallStatus.connecting)
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        IconButton(
          onPressed: n.disconnect,
          icon: Icon(Icons.call_end_rounded, color: c.wrong),
        ),
      ],
    );
  }
}

/// Video tiles of every participant with a camera on; shrinks while a
/// question is open so the quiz keeps the screen.
class VideoStrip extends ConsumerWidget {
  const VideoStrip({required this.roomId, super.key, this.compact = false});

  final String roomId;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final call = ref.watch(callControllerProvider(roomId));
    final room = ref.read(callControllerProvider(roomId).notifier).room;
    if (room == null || call.status != CallStatus.connected) return const SizedBox.shrink();
    final tracks = <(String, lk.VideoTrack)>[];
    final local = room.localParticipant;
    if (local != null) {
      for (final pub in local.videoTrackPublications) {
        if (pub.track != null && !pub.muted) tracks.add((local.name, pub.track!));
      }
    }
    for (final p in room.remoteParticipants.values) {
      for (final pub in p.videoTrackPublications) {
        if (pub.track != null && !pub.muted && pub.subscribed) tracks.add((p.name, pub.track!));
      }
    }
    if (tracks.isEmpty) return const SizedBox.shrink();
    final size = compact ? 64.0 : 110.0;
    return SizedBox(
      height: size,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: tracks.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) => ClipRRect(
          borderRadius: BorderRadius.circular(LammaRadius.md),
          child: SizedBox(
            width: size * 1.3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                lk.VideoTrackRenderer(tracks[i].$2),
                Positioned(
                  left: 6,
                  bottom: 4,
                  child: Text(
                    tracks[i].$1,
                    style: LammaType.labelSm.copyWith(
                      color: c.textPrimary,
                      shadows: const [Shadow(blurRadius: 4)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
