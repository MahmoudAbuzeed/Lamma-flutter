import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import '../../../core/theme/theme.dart';
import '../data/call_controller.dart';

/// One participant's camera as the screen's main picture: the player on
/// stage in Aflam. It takes the room it is given and shows the whole frame,
/// never a crop: an actor is read from head to hands, held upright or sideways.
/// While that camera cannot be drawn (not in the call, camera off, not here
/// yet) it shows [placeholder] on the same dark stage.
class StageVideo extends ConsumerWidget {
  const StageVideo({
    required this.roomId,
    required this.userId,
    required this.placeholder,
    super.key,
  });

  final String roomId;

  /// LiveKit identities are user ids.
  final String userId;
  final Widget placeholder;

  static lk.VideoTrack? _trackOf(lk.Room? room, String userId) {
    if (room == null) return null;
    final local = room.localParticipant;
    if (local != null && local.identity == userId) {
      for (final pub in local.videoTrackPublications) {
        if (pub.track != null && !pub.muted) return pub.track;
      }
      return null;
    }
    for (final p in room.remoteParticipants.values) {
      if (p.identity != userId) continue;
      for (final pub in p.videoTrackPublications) {
        if (pub.track != null && !pub.muted && pub.subscribed) return pub.track;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = callControllerProvider(roomId);
    // A camera appearing or going changes the signature; nothing else rebuilds the stage.
    final connected = ref.watch(
      provider.select((s) => (s.status == CallStatus.connected, s.videoSignature)),
    );
    final track = connected.$1 ? _trackOf(ref.read(provider.notifier).room, userId) : null;
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(LammaRadius.lg + context.feel.radiusBoost),
        child: ColoredBox(
          color: Theme.of(context).colorScheme.scrim,
          child: track == null
              ? Center(child: placeholder)
              : lk.VideoTrackRenderer(
                  track,
                  key: ValueKey(track.sid),
                  fit: lk.VideoViewFit.contain,
                ),
        ),
      ),
    );
  }
}
