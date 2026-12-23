import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../call/data/call_controller.dart';
import '../../match/domain/match_models.dart';
import '../../rooms/domain/room_models.dart';
import '../data/watch_room_controller.dart';
import '../domain/moderation_models.dart';
import 'moderate_sheet.dart';

/// A super admin in a reported room unseen: what the room shows, its call to listen to, and Moderate
/// on each person. Nothing here sends anything to the room.
class WatchRoomScreen extends ConsumerWidget {
  const WatchRoomScreen({required this.roomId, super.key});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final view = ref.watch(watchRoomControllerProvider(roomId));
    final room = view.room;
    final title = (room?.room.title?.trim().isNotEmpty ?? false)
        ? room!.room.title!.trim()
        : l10n.modWatchTitle;
    return LammaScaffold(
      appBar: LammaAppBar(title: title),
      body: switch (view.status) {
        WatchStatus.connecting => const Center(child: CircularProgressIndicator()),
        WatchStatus.failed => EmptyState(
          title: l10n.modWatchFailed,
          body: view.errorCode == 'ROOM_NOT_REPORTED' ? l10n.modNotReported : view.errorCode,
          mood: MascotMood.oops,
        ),
        WatchStatus.closed when room == null => EmptyState(
          title: l10n.modRoomClosed,
          mood: MascotMood.sleepy,
        ),
        _ => RefreshIndicator(
          onRefresh: ref.read(watchRoomControllerProvider(roomId).notifier).refresh,
          child: ListView(
            padding: const EdgeInsets.all(LammaSpace.gutter),
            children: [
              _HiddenBanner(
                over: switch (view.status) {
                  WatchStatus.closed => l10n.modRoomClosed,
                  WatchStatus.ended => l10n.modWatchEnded,
                  _ => null,
                },
              ),
              const SizedBox(height: LammaSpace.md),
              if (view.seat != null && view.status == WatchStatus.watching) ...[
                _WatchCall(seat: view.seat!),
                const SizedBox(height: LammaSpace.md),
              ],
              if (room != null) _People(roomId: roomId, room: room),
              if (view.match != null) ...[
                const SizedBox(height: LammaSpace.md),
                _MatchCard(match: view.match!),
              ],
              if (room != null) ...[
                const SizedBox(height: LammaSpace.md),
                Text(
                  [
                    room.room.isPublic ? l10n.modPublic : l10n.modPrivate,
                    if (room.room.code.isNotEmpty) l10n.modRoomCode(room.room.code),
                  ].join(' · '),
                  style: LammaType.labelMd.copyWith(color: c.textMuted),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      },
    );
  }
}

class _HiddenBanner extends StatelessWidget {
  const _HiddenBanner({required this.over});

  /// Why the watch is over; null while it goes on.
  final String? over;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final closed = over != null;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(LammaSpace.md),
        decoration: ShapeDecoration(
          color: (closed ? c.wrong : c.lilac).withValues(alpha: 0.14),
          shape: LammaShape.squircle(LammaRadius.md),
        ),
        child: Row(
          children: [
            Icon(closed ? LammaIcons.close : LammaIcons.eyeOff, color: closed ? c.wrong : c.lilac),
            const SizedBox(width: LammaSpace.sm),
            Expanded(
              child: Text(
                over ?? l10n.modHiddenBanner,
                style: LammaType.bodyMd.copyWith(color: c.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The room's call, joined on a hidden seat that may only listen and watch.
class _WatchCall extends ConsumerStatefulWidget {
  const _WatchCall({required this.seat});

  final WatchSeat seat;

  @override
  ConsumerState<_WatchCall> createState() => _WatchCallState();
}

enum _CallStatus { off, connecting, on }

class _WatchCallState extends ConsumerState<_WatchCall> {
  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _listener;
  _CallStatus _status = _CallStatus.off;
  bool _sound = true;

  @override
  void dispose() {
    unawaited(_hangUp());
    super.dispose();
  }

  Future<void> _join() async {
    setState(() => _status = _CallStatus.connecting);
    final room = ref.read(callRoomFactoryProvider)(
      const lk.RoomOptions(adaptiveStream: true, dynacast: false),
    );
    _room = room;
    _listener = room.createListener()
      ..on<lk.ParticipantConnectedEvent>((_) => _redraw())
      ..on<lk.ParticipantDisconnectedEvent>((_) => _redraw())
      ..on<lk.ActiveSpeakersChangedEvent>((_) => _redraw())
      ..on<lk.TrackSubscribedEvent>((e) {
        if (e.track is lk.AudioTrack && !_sound) unawaited(e.track.disable());
        _redraw();
      })
      ..on<lk.TrackUnsubscribedEvent>((_) => _redraw())
      ..on<lk.TrackMutedEvent>((_) => _redraw())
      ..on<lk.TrackUnmutedEvent>((_) => _redraw())
      ..on<lk.RoomDisconnectedEvent>((_) {
        if (mounted) setState(() => _status = _CallStatus.off);
      });
    try {
      await room.connect(widget.seat.url, widget.seat.token);
      if (mounted) setState(() => _status = _CallStatus.on);
    } catch (e) {
      await _hangUp();
      if (mounted) {
        setState(() => _status = _CallStatus.off);
        showError(context, e);
      }
    }
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  Future<void> _hangUp() async {
    final room = _room;
    _room = null;
    await _listener?.dispose();
    _listener = null;
    await room?.disconnect();
    await room?.dispose();
  }

  Future<void> _leave() async {
    await _hangUp();
    if (mounted) setState(() => _status = _CallStatus.off);
  }

  void _toggleSound() {
    setState(() => _sound = !_sound);
    for (final p in _room?.remoteParticipants.values ?? const <lk.RemoteParticipant>[]) {
      for (final pub in p.audioTrackPublications) {
        final t = pub.track;
        if (t != null) unawaited(_sound ? t.enable() : t.disable());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final people = _room?.remoteParticipants.values.toList() ?? const <lk.RemoteParticipant>[];
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LammaIcons.headset, color: c.textSecondary),
              const SizedBox(width: LammaSpace.sm),
              Expanded(
                child: Text(l10n.modCall, style: LammaType.titleMd.copyWith(color: c.textPrimary)),
              ),
              if (_status == _CallStatus.on) ...[
                IconButton(
                  tooltip: _sound ? l10n.modSoundOff : l10n.modSoundOn,
                  onPressed: _toggleSound,
                  icon: Icon(_sound ? LammaIcons.volume : LammaIcons.micOff),
                ),
                IconButton(
                  tooltip: l10n.modStopListening,
                  onPressed: _leave,
                  icon: Icon(LammaIcons.callEnd, color: c.wrong),
                ),
              ],
            ],
          ),
          if (_status != _CallStatus.on) ...[
            const SizedBox(height: LammaSpace.sm),
            LammaButton(
              key: const ValueKey('mod-listen'),
              label: l10n.modListen,
              icon: const Icon(LammaIcons.headset),
              size: LammaButtonSize.md,
              kind: LammaButtonKind.secondary,
              loading: _status == _CallStatus.connecting,
              onPressed: _status == _CallStatus.off ? _join : null,
            ),
          ] else if (people.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: LammaSpace.sm),
              child: Text(l10n.modCallEmpty, style: LammaType.bodyMd.copyWith(color: c.textMuted)),
            )
          else ...[
            const SizedBox(height: LammaSpace.sm),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: LammaSpace.sm,
              crossAxisSpacing: LammaSpace.sm,
              childAspectRatio: 3 / 4,
              children: [for (final p in people) _Tile(participant: p)],
            ),
          ],
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.participant});

  final lk.RemoteParticipant participant;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    lk.VideoTrack? video;
    for (final pub in participant.videoTrackPublications) {
      final t = pub.track;
      if (pub.subscribed && !pub.muted && t is lk.VideoTrack) {
        video = t;
        break;
      }
    }
    final micOn = participant.audioTrackPublications.any((p) => !p.muted);
    final name = participant.name.isNotEmpty ? participant.name : participant.identity;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: c.surfaceRaised,
        shape: LammaShape.squircle(
          LammaRadius.md,
          side: participant.isSpeaking ? BorderSide(color: c.correct, width: 2) : BorderSide.none,
        ),
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: LammaShape.squircle(LammaRadius.md)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (video != null)
              lk.VideoTrackRenderer(video, fit: lk.VideoViewFit.cover)
            else
              Center(child: UserAvatar(name: name, size: 56)),
            PositionedDirectional(
              start: LammaSpace.xs,
              end: LammaSpace.xs,
              bottom: LammaSpace.xs,
              child: Row(
                children: [
                  Icon(
                    micOn ? LammaIcons.mic : LammaIcons.micOff,
                    size: LammaIconSize.xs,
                    color: micOn ? c.correct : c.textMuted,
                  ),
                  const SizedBox(width: LammaSpace.xs),
                  Expanded(
                    child: Text(
                      name,
                      style: LammaType.labelSm.copyWith(color: c.textPrimary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Everyone in the room, with Moderate on each.
class _People extends StatelessWidget {
  const _People({required this.roomId, required this.room});

  final String roomId;
  final RoomState room;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final everyone = [...room.players, ...room.spectators];
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.modPeople(everyone.length),
            style: LammaType.titleMd.copyWith(color: c.textPrimary),
          ),
          for (final p in everyone)
            Padding(
              padding: const EdgeInsets.only(top: LammaSpace.sm),
              child: Row(
                children: [
                  UserAvatar(name: p.name, imageUrl: p.avatarUrl, size: 36),
                  const SizedBox(width: LammaSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: LammaType.titleMd.copyWith(color: c.textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          [
                            if (p.isHost) l10n.modHost else if (p.isSpectator) l10n.modSpectator,
                            if (!p.connected) l10n.modAway,
                          ].join(' · '),
                          style: LammaType.labelSm.copyWith(color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    key: ValueKey('mod-person-${p.userId}'),
                    onPressed: () => showModerateSheet(
                      context,
                      userId: p.userId,
                      name: p.name,
                      avatarUrl: p.avatarUrl,
                      roomId: roomId,
                    ),
                    child: Text(l10n.modModerate),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  const _MatchCard({required this.match});

  final MatchSnapshot match;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final prompt = match.item?.item.prompt.text?.trim();
    final board = match.standings.isNotEmpty ? match.standings : match.players;
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            [
              (match.quiz?['title'] as String?) ??
                  (match.mode?['name'] as String?) ??
                  l10n.modMatch,
              match.phase,
            ].join(' · '),
            style: LammaType.titleMd.copyWith(color: c.textPrimary),
          ),
          if (match.itemIdx >= 0 && match.itemCount > 0)
            Text(
              l10n.modQuestionOf(match.itemIdx + 1, match.itemCount),
              style: LammaType.labelMd.copyWith(color: c.textSecondary),
            ),
          if (prompt != null && prompt.isNotEmpty) ...[
            const SizedBox(height: LammaSpace.sm),
            Text(prompt, style: LammaType.bodyLg.copyWith(color: c.textPrimary)),
          ],
          if (board.isNotEmpty) ...[
            const SizedBox(height: LammaSpace.sm),
            for (final s in board.take(12))
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.name,
                      style: LammaType.bodyMd.copyWith(color: c.textPrimary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    '${s.score}',
                    style: LammaType.statSm.copyWith(color: c.textSecondary),
                    textDirection: TextDirection.ltr,
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
