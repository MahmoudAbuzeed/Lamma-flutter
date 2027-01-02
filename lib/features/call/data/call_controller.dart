import 'dart:async';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/errors/error_reporter.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../rooms/data/room_controller.dart';
import '../../rooms/data/rooms_repository.dart';
import '../../rooms/domain/room_models.dart';
import '../../social/data/social_repository.dart';

part 'call_controller.freezed.dart';
part 'call_controller.g.dart';

enum CallStatus { off, connecting, connected, failed, unavailable }

/// Something the player should be told about their call.
enum CallNotice {
  /// The microphone could not be turned on (no permission, or in use).
  micBlocked,

  /// The camera could not be turned on.
  cameraBlocked,

  /// The host took the player out of the call.
  removed,

  /// The connection was lost and could not be restored.
  dropped,

  /// This server has no calls (yet): said once, then the call bar goes.
  unavailable,
}

@freezed
abstract class CallParticipant with _$CallParticipant {
  const factory CallParticipant({
    required String identity,
    @Default('') String name,
    @Default(false) bool speaking,
    @Default(false) bool micOn,
    @Default(false) bool camOn,
    @Default(false) bool isLocal,
  }) = _CallParticipant;
}

@freezed
abstract class CallState with _$CallState {
  const factory CallState({
    @Default(CallStatus.off) CallStatus status,
    @Default(false) bool micOn,
    @Default(false) bool camOn,
    @Default(false) bool videoAllowed,
    @Default(false) bool canPublish,

    /// False while the server holds my microphone (an Aflam actor on stage):
    /// the camera stays mine, the mic button does nothing.
    @Default(true) bool micAllowed,

    /// The connection dropped and LiveKit is restoring it.
    @Default(false) bool reconnecting,
    @Default(<CallParticipant>[]) List<CallParticipant> participants,

    /// Ids of the camera tracks that can be drawn now, mine first.
    @Default(<String>[]) List<String> videoTracks,
    String? errorCode,

    /// The latest notice; [noticeSeq] goes up each time one is raised.
    CallNotice? notice,
    @Default(0) int noticeSeq,
  }) = _CallState;

  const CallState._();

  /// LiveKit identities are user ids.
  bool isSpeaking(String userId) {
    for (final p in participants) {
      if (p.identity == userId) return p.speaking;
    }
    return false;
  }

  /// Changes only when a camera tile appears or goes, so video tiles rebuild
  /// for that and not for every speaking change.
  String get videoSignature => videoTracks.join(',');
}

/// A camera in the call that can be drawn now.
typedef LiveCamera = ({String userId, String name, lk.VideoTrack track, bool mine});

typedef CallRoomFactory = lk.Room Function(lk.RoomOptions options);

/// Builds the LiveKit room of a call. Tests swap it for a fake.
@Riverpod(keepAlive: true)
CallRoomFactory callRoomFactory(Ref ref) =>
    (options) => lk.Room(roomOptions: options);

/// The LiveKit audio/video call of one social room. `LIVEKIT_OFF` is a normal
/// state: the UI hides the call controls and play goes on without it.
@riverpod
class CallController extends _$CallController {
  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _listener;
  late SfxService _sfx;

  /// The mic and camera state the room was last told about.
  (bool, bool)? _mirrored;

  /// People I blocked: never heard or seen in my calls.
  Set<String> _blocked = const {};

  /// People I must not hear for now (the side naming an Aflam title in secret).
  Set<String> _hushed = const {};

  /// The only people who may hear me for now (my side, while a Teams question
  /// is open), or null for everyone in the call.
  Set<String>? _confidants;

  /// The room was told to hold my microphone back: it has to be told again
  /// that everyone may hear me, also when that came while the line was down.
  bool _confiding = false;

  /// Whether I want my microphone open: what I last chose, not what LiveKit
  /// reports (a held microphone reads as off).
  bool _micWanted = false;

  /// The server holds my microphone and I wanted it open: it opens again
  /// when the permission comes back.
  bool _resumeMic = false;

  /// The camera capture of the room's plan, and the one an actor on stage may use.
  lk.VideoParameters _baseVideo = lk.VideoParametersPresets.h360_169;
  lk.VideoParameters _stageVideo = lk.VideoParametersPresets.h360_169;
  bool _onStage = false;

  @override
  CallState build(String roomId) {
    _sfx = ref.watch(sfxServiceProvider);
    // The provider goes when the player leaves the room. Its state cannot be
    // read by then, so the teardown works on the LiveKit room alone.
    ref.onDispose(() => unawaited(_hangUp()));
    ref.listen(blockedIdsProvider, (_, next) {
      _blocked = next;
      _refresh();
    }, fireImmediately: true);
    return const CallState();
  }

  /// The cameras that can be drawn now, mine first. [CallState.videoSignature] changes with them.
  List<LiveCamera> liveCameras() {
    final room = _room;
    if (room == null) return const [];
    final local = room.localParticipant;
    return [
      if (local != null)
        for (final pub in local.videoTrackPublications)
          if (pub.track case final track? when !pub.muted)
            (userId: local.identity, name: local.name, track: track, mine: true),
      for (final p in room.remoteParticipants.values)
        for (final pub in p.videoTrackPublications)
          if (pub.track case final track? when !pub.muted && pub.subscribed)
            (userId: p.identity, name: p.name, track: track, mine: false),
    ];
  }

  Future<void> connect() async {
    if (state.status == CallStatus.connecting || state.status == CallStatus.connected) return;
    state = state.copyWith(status: CallStatus.connecting, errorCode: null);
    LiveKitGrant grant;
    try {
      grant = await ref.read(roomsRepositoryProvider).livekitToken(roomId);
    } on ApiHttpError catch (e) {
      if (!ref.mounted) return;
      final off = e.isFlagOff || e.code == 'LIVEKIT_OFF';
      state = state.copyWith(
        status: off ? CallStatus.unavailable : CallStatus.failed,
        errorCode: e.code,
      );
      // The button was tapped: saying why it goes is better than letting it vanish.
      if (off) _notify(CallNotice.unavailable);
      return;
    } on ApiException catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(status: CallStatus.failed, errorCode: e.code);
      return;
    }
    if (!ref.mounted) return;
    _baseVideo = _videoFor(grant.maxVideoHeight);
    _stageVideo = _videoFor(grant.stageVideoHeight);
    final room = ref.read(callRoomFactoryProvider)(
      lk.RoomOptions(
        adaptiveStream: grant.adaptiveStream,
        dynacast: grant.dynacast,
        defaultVideoPublishOptions: lk.VideoPublishOptions(simulcast: grant.simulcast),
        defaultCameraCaptureOptions: lk.CameraCaptureOptions(params: _baseVideo),
      ),
    );
    _room = room;
    _listener = room.createListener()
      ..on<lk.ParticipantConnectedEvent>((_) {
        // Someone new is on nobody's list: they would not see my camera either.
        _applyConfidants();
        _refresh();
      })
      ..on<lk.ParticipantDisconnectedEvent>((_) => _refresh())
      ..on<lk.ParticipantNameUpdatedEvent>((_) => _refresh())
      ..on<lk.ActiveSpeakersChangedEvent>((_) => _refresh())
      ..on<lk.TrackPublishedEvent>((_) => _refresh())
      ..on<lk.TrackUnpublishedEvent>((_) => _refresh())
      // A camera is drawable once its track is subscribed, which comes after
      // it is published.
      ..on<lk.TrackSubscribedEvent>((_) => _refresh())
      ..on<lk.TrackUnsubscribedEvent>((_) => _refresh())
      ..on<lk.LocalTrackPublishedEvent>((_) {
        // A permission given track by track does not cover a camera opened after it.
        _applyConfidants();
        _refresh();
      })
      ..on<lk.LocalTrackUnpublishedEvent>((_) => _refresh())
      ..on<lk.TrackMutedEvent>((e) {
        // Muted by the host or by me: either way the mic stays shut after an Aflam turn.
        if (e.participant is lk.LocalParticipant && e.publication.kind == lk.TrackType.AUDIO) {
          _micWanted = false;
        }
        _refresh();
      })
      ..on<lk.TrackUnmutedEvent>((_) => _refresh())
      ..on<lk.ParticipantPermissionsUpdatedEvent>(_onPermissions)
      ..on<lk.RoomReconnectingEvent>((_) => _setReconnecting(true))
      ..on<lk.RoomReconnectedEvent>((_) {
        // Everyone is listed again after a reconnect, with no event each, and
        // who may hear me is not kept across a new connection.
        _setReconnecting(false);
        _applyConfidants();
        _refresh();
      })
      ..on<lk.RoomDisconnectedEvent>((e) => unawaited(_onDisconnected(room, e.reason)));
    try {
      await room.connect(grant.url, grant.token);
    } catch (e, stack) {
      // A failed connect leaves the player with "couldn't join" alone; the reason is kept.
      ref.read(errorReporterProvider).record(e, stack, source: 'call_connect');
      await _hangUp();
      if (ref.mounted) {
        state = state.copyWith(status: CallStatus.failed, errorCode: 'LIVEKIT_CONNECT');
      }
      return;
    }
    // The player left the room, or hung up, while the call was connecting.
    if (!ref.mounted || _room != room) {
      await _release(room);
      return;
    }
    // Joining during a Teams question: before my microphone opens, not after.
    _applyConfidants();
    // Joining as the Aflam actor mid-turn: the token carries no microphone.
    final local = room.localParticipant;
    final micAllowed = local == null || _maySend(local.permissions, 'MICROPHONE');
    var micBlocked = false;
    if (grant.canPublish && micAllowed) {
      try {
        await local?.setMicrophoneEnabled(true);
        _micWanted = true;
      } catch (_) {
        // No mic permission: stay in the call as a listener.
        micBlocked = true;
      }
      if (!ref.mounted || _room != room) return;
    }
    _resumeMic = grant.canPublish && !micAllowed;
    state = state.copyWith(
      status: CallStatus.connected,
      reconnecting: false,
      videoAllowed: grant.videoAllowed,
      canPublish: grant.canPublish,
      micAllowed: micAllowed,
    );
    _refresh();
    if (micBlocked) _notify(CallNotice.micBlocked);
  }

  /// Whether [permissions] let [source] be published; no list means every source.
  static bool _maySend(lk.ParticipantPermissions permissions, String source) =>
      permissions.canPublishSources.isEmpty ||
      permissions.canPublishSources.any((s) => s.name.toUpperCase() == source);

  static lk.VideoParameters _videoFor(int height) =>
      height >= 720 ? lk.VideoParametersPresets.h720_169 : lk.VideoParametersPresets.h360_169;

  /// Reads who is in the call, what they publish, and my own mic and camera.
  void _refresh() {
    final room = _room;
    if (room == null || !ref.mounted) return;
    final list = <CallParticipant>[];
    final videos = <String>[];
    var mic = false;
    var cam = false;
    final local = room.localParticipant;
    if (local != null) {
      mic = local.isMicrophoneEnabled();
      cam = local.isCameraEnabled();
      list.add(
        CallParticipant(
          identity: local.identity,
          name: local.name,
          speaking: local.isSpeaking,
          micOn: mic,
          camOn: cam,
          isLocal: true,
        ),
      );
      for (final pub in local.videoTrackPublications) {
        if (pub.track != null && !pub.muted) videos.add(pub.sid);
      }
    }
    for (final p in room.remoteParticipants.values) {
      if (_blocked.contains(p.identity)) {
        _silence(p);
        continue;
      }
      if (_hushed.contains(p.identity)) _mute(p);
      list.add(
        CallParticipant(
          identity: p.identity,
          name: p.name,
          speaking: p.isSpeaking,
          micOn: p.audioTrackPublications.any((t) => !t.muted),
          camOn: p.videoTrackPublications.any((t) => !t.muted),
        ),
      );
      for (final pub in p.videoTrackPublications) {
        if (pub.track != null && !pub.muted && pub.subscribed) videos.add(pub.sid);
      }
    }
    state = state.copyWith(participants: list, videoTracks: videos, micOn: mic, camOn: cam);
    _mirror();
  }

  /// Stops receiving [p]'s microphone and camera. LiveKit subscribes to a new
  /// track on its own, so this runs again on every refresh.
  void _silence(lk.RemoteParticipant p) {
    for (final pub in [...p.audioTrackPublications, ...p.videoTrackPublications]) {
      if (pub.subscribed) unawaited(pub.unsubscribe());
    }
  }

  /// Stops receiving [p]'s microphone; their camera stays.
  void _mute(lk.RemoteParticipant p) {
    for (final pub in p.audioTrackPublications) {
      if (pub.subscribed) unawaited(pub.unsubscribe());
    }
  }

  /// The people in [userIds] are not heard until a later call leaves them
  /// out. The side on stage in Aflam uses it while the other side agrees on a
  /// title aloud: the server does not separate the audio.
  void hush(Set<String> userIds) {
    if (!ref.mounted) return;
    if (_hushed.length == userIds.length && _hushed.containsAll(userIds)) return;
    final freed = _hushed.difference(userIds);
    _hushed = Set.of(userIds);
    final room = _room;
    if (room == null) return;
    for (final p in room.remoteParticipants.values) {
      if (!freed.contains(p.identity) || _blocked.contains(p.identity)) continue;
      for (final pub in p.audioTrackPublications) {
        if (!pub.subscribed) unawaited(pub.subscribe());
      }
    }
    _refresh();
  }

  /// Only the people in [userIds] hear my microphone until a later call says
  /// otherwise; with null everyone does again. A Teams side talks among
  /// itself while a question is open: the LiveKit server holds this for what
  /// I publish, so the other side cannot listen in. Everyone still sees me.
  void confide(Set<String>? userIds) {
    if (!ref.mounted) return;
    final before = _confidants;
    if (before == null && userIds == null) return;
    if (before != null && userIds != null) {
      if (before.length == userIds.length && before.containsAll(userIds)) return;
    }
    _confidants = userIds == null ? null : Set.of(userIds);
    _applyConfidants();
  }

  void _applyConfidants() {
    final room = _room;
    final local = room?.localParticipant;
    if (room == null || local == null) return;
    final ids = _confidants;
    if (ids == null) {
      if (_confiding) local.setTrackSubscriptionPermissions(allParticipantsAllowed: true);
      return;
    }
    _confiding = true;
    final cameras = [for (final pub in local.videoTrackPublications) pub.sid];
    local.setTrackSubscriptionPermissions(
      allParticipantsAllowed: false,
      trackPermissions: [
        for (final id in {...ids, ...room.remoteParticipants.keys})
          ids.contains(id)
              ? lk.ParticipantTrackPermission(id, true, null)
              : lk.ParticipantTrackPermission(id, false, cameras),
      ],
    );
  }

  /// Asks for [userId]'s camera at its best layer and everyone else's at
  /// their lowest, or with null for everyone's best again (adaptive stream
  /// still lowers what a small tile receives).
  void spotlight(String? userId) {
    final room = _room;
    if (room == null || !ref.mounted) return;
    for (final p in room.remoteParticipants.values) {
      final quality = userId == null || p.identity == userId
          ? lk.VideoQuality.HIGH
          : lk.VideoQuality.LOW;
      for (final pub in p.videoTrackPublications) {
        if (pub.subscribed) unawaited(pub.setVideoQuality(quality));
      }
    }
  }

  /// On stage my camera is the screen for everyone, so it may capture at the
  /// stage height whatever the plan; off stage it goes back to the plan's.
  Future<void> setOnStage({required bool onStage}) async {
    if (!ref.mounted || _onStage == onStage) return;
    _onStage = onStage;
    if (_stageVideo == _baseVideo) return;
    final local = _room?.localParticipant;
    if (local == null) return;
    final options = lk.CameraCaptureOptions(params: onStage ? _stageVideo : _baseVideo);
    for (final pub in local.videoTrackPublications) {
      final track = pub.track;
      if (track == null || pub.source != lk.TrackSource.camera) continue;
      try {
        await track.restartTrack(options);
      } catch (_) {
        // The camera keeps the capture it had.
      }
    }
  }

  /// Joins the call if needed and turns my camera on: an Aflam player is seen.
  Future<void> ensureCamera() async {
    if (state.status == CallStatus.off || state.status == CallStatus.failed) await connect();
    if (!ref.mounted || state.status != CallStatus.connected) return;
    if (!state.camOn && state.videoAllowed && state.canPublish) await toggleCam();
  }

  /// A host changing my role changes what I may publish, mid-call. So does an
  /// Aflam turn: the actor's microphone is taken for it and given back after.
  void _onPermissions(lk.ParticipantPermissionsUpdatedEvent e) {
    if (e.participant is! lk.LocalParticipant || !ref.mounted) return;
    final micAllowed = _maySend(e.permissions, 'MICROPHONE');
    final wasAllowed = state.micAllowed;
    // The server unpublishes the track as it takes the permission, and that
    // can be seen first: what I wanted decides, not what is on right now.
    if (wasAllowed && !micAllowed) _resumeMic = _micWanted;
    state = state.copyWith(
      canPublish: e.permissions.canPublish,
      videoAllowed: e.permissions.canPublish && _maySend(e.permissions, 'CAMERA'),
      micAllowed: micAllowed,
    );
    _refresh();
    if (micAllowed && !wasAllowed && _resumeMic && e.permissions.canPublish) {
      _resumeMic = false;
      unawaited(_restoreMic());
    }
  }

  Future<void> _restoreMic() async {
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(true);
      _micWanted = true;
    } catch (_) {
      // The mic button is there for the player to try again.
    }
    _refresh();
  }

  void _setReconnecting(bool value) {
    if (ref.mounted) state = state.copyWith(reconnecting: value);
  }

  /// The server ended the call, or the network did: my own hang-up stops
  /// listening first, so it never comes through here.
  Future<void> _onDisconnected(lk.Room room, lk.DisconnectReason? reason) async {
    if (_room != room) return;
    await _hangUp();
    if (!ref.mounted) return;
    _reset();
    switch (reason) {
      case lk.DisconnectReason.participantRemoved:
        _notify(CallNotice.removed);
      case lk.DisconnectReason.clientInitiated ||
          lk.DisconnectReason.roomDeleted ||
          lk.DisconnectReason.duplicateIdentity:
        break;
      default:
        _notify(CallNotice.dropped);
    }
  }

  Future<void> toggleMic() async {
    final local = _room?.localParticipant;
    if (local == null || !state.canPublish || !state.micAllowed) return;
    final on = !state.micOn;
    try {
      await local.setMicrophoneEnabled(on);
      _micWanted = on;
    } catch (_) {
      _notify(CallNotice.micBlocked);
    }
    _refresh();
  }

  Future<void> toggleCam() async {
    final local = _room?.localParticipant;
    if (local == null || !state.videoAllowed || !state.canPublish) return;
    final on = !state.camOn;
    try {
      await local.setCameraEnabled(
        on,
        cameraCaptureOptions: _onStage ? lk.CameraCaptureOptions(params: _stageVideo) : null,
      );
      // The server sees who joins a call, not who shows their face in it.
      ref.read(analyticsProvider).track('call_camera', props: {'on': on});
    } catch (_) {
      _notify(CallNotice.cameraBlocked);
    }
    _refresh();
  }

  void _notify(CallNotice notice) {
    if (!ref.mounted) return;
    state = state.copyWith(notice: notice, noticeSeq: state.noticeSeq + 1);
  }

  /// Tells the room what my mic and camera are doing (`media:state`).
  void _mirror() {
    if (!ref.mounted) return;
    final now = state.status == CallStatus.connected ? (state.micOn, state.camOn) : (false, false);
    if (_mirrored == now || (_mirrored == null && state.status != CallStatus.connected)) return;
    _mirrored = now;
    ref.read(roomControllerProvider(roomId).notifier).sendMediaState(mic: now.$1, cam: now.$2);
  }

  Future<void> disconnect() async {
    await _hangUp();
    if (ref.mounted) _reset();
  }

  void _reset() {
    state = CallState(notice: state.notice, noticeSeq: state.noticeSeq);
    _micWanted = false;
    _resumeMic = false;
    _onStage = false;
    _hushed = const {};
    _mirror();
  }

  /// Leaves the LiveKit room. Touches neither `state` nor `ref`, so it also
  /// runs once the provider is disposed.
  Future<void> _hangUp() async {
    final room = _room;
    final listener = _listener;
    _room = null;
    _confiding = false;
    _listener = null;
    try {
      await listener?.dispose();
    } catch (_) {
      // Nothing to release.
    }
    if (room == null) return;
    await _release(room);
    await _sfx.reclaimSession();
  }

  Future<void> _release(lk.Room room) async {
    try {
      await room.disconnect();
    } catch (_) {
      // Already closed by the server.
    }
    try {
      await room.dispose();
    } catch (_) {
      // Already disposed.
    }
  }
}
