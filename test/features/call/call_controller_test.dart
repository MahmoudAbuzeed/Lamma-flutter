import 'dart:async';
import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/analytics/analytics_service.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/features/social/domain/social_models.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
// The sources of a publish permission are the wire enum, which the package keeps to itself.
import 'package:livekit_client/src/proto/livekit_models.pbenum.dart' as pb;

const _roomId = 'r1';

class _Local extends Fake implements lk.LocalParticipant {
  bool mic = false;
  bool cam = false;
  Exception? micError;
  Exception? camError;
  lk.CameraCaptureOptions? cameraOptions;

  @override
  lk.ParticipantPermissions permissions = const lk.ParticipantPermissions(
    canSubscribe: true,
    canPublish: true,
  );

  /// The last word on who may hear and see me: null for everyone, else each
  /// person's whole or per-track permission.
  Map<String, Object>? allowed;
  int permissionCalls = 0;
  final cameras = <_LocalCamera>[];

  @override
  void setTrackSubscriptionPermissions({
    required bool allParticipantsAllowed,
    List<lk.ParticipantTrackPermission> trackPermissions = const [],
  }) {
    permissionCalls++;
    allowed = allParticipantsAllowed
        ? null
        : {
            for (final p in trackPermissions)
              p.participantIdentity: p.allTracksAllowed ? 'all' : p.allowedTrackSids!,
          };
  }

  @override
  String get identity => 'me';
  @override
  String get name => 'Mona';
  @override
  bool get isSpeaking => false;
  @override
  bool isMicrophoneEnabled() => mic;
  @override
  bool isCameraEnabled() => cam;
  @override
  List<lk.LocalTrackPublication<lk.LocalVideoTrack>> get videoTrackPublications => cameras;

  @override
  Future<lk.LocalTrackPublication?> setMicrophoneEnabled(
    bool enabled, {
    lk.AudioCaptureOptions? audioCaptureOptions,
  }) async {
    if (micError != null) throw micError!;
    mic = enabled;
    return null;
  }

  @override
  Future<lk.LocalTrackPublication?> setCameraEnabled(
    bool enabled, {
    lk.CameraCaptureOptions? cameraCaptureOptions,
  }) async {
    if (camError != null) throw camError!;
    cam = enabled;
    cameraOptions = cameraCaptureOptions;
    return null;
  }
}

class _LocalCamera extends Fake implements lk.LocalTrackPublication<lk.LocalVideoTrack> {
  _LocalCamera(this.sid);

  @override
  final String sid;
  @override
  lk.LocalVideoTrack? get track => null;
  @override
  bool get muted => false;
}

class _VideoTrack extends Fake implements lk.RemoteVideoTrack;

class _Camera extends Fake implements lk.RemoteTrackPublication<lk.RemoteVideoTrack> {
  _Camera(this.sid);

  @override
  final String sid;
  @override
  lk.RemoteVideoTrack? track;
  @override
  bool muted = false;
  @override
  bool get subscribed => track != null;

  int unsubscribes = 0;
  final qualities = <lk.VideoQuality>[];

  @override
  Future<void> unsubscribe() async {
    unsubscribes++;
    track = null;
  }

  @override
  Future<void> setVideoQuality(lk.VideoQuality newValue) async => qualities.add(newValue);
}

class _Mic extends Fake implements lk.RemoteTrackPublication<lk.RemoteAudioTrack> {
  @override
  bool subscribed = true;
  @override
  bool muted = false;

  @override
  Future<void> subscribe() async => subscribed = true;

  @override
  Future<void> unsubscribe() async => subscribed = false;
}

class _Remote extends Fake implements lk.RemoteParticipant {
  _Remote(this.identity, this.name);

  @override
  final String identity;
  @override
  final String name;
  final cameras = <_Camera>[];
  final mics = <_Mic>[];

  @override
  bool get isSpeaking => false;
  @override
  List<lk.RemoteTrackPublication<lk.RemoteAudioTrack>> get audioTrackPublications => mics;
  @override
  List<lk.RemoteTrackPublication<lk.RemoteVideoTrack>> get videoTrackPublications => cameras;
}

class _Room extends Fake implements lk.Room {
  final emitter = lk.EventsEmitter<lk.RoomEvent>();
  final local = _Local();
  final remotes = <String, lk.RemoteParticipant>{};
  Completer<void>? connectGate;
  Exception? connectError;
  int disconnects = 0;
  int disposes = 0;

  @override
  lk.EventsListener<lk.RoomEvent> createListener({bool synchronized = false}) =>
      lk.EventsListener<lk.RoomEvent>(emitter);

  @override
  Future<void> connect(
    String url,
    String token, {
    lk.ConnectOptions? connectOptions,
    lk.RoomOptions? roomOptions,
    lk.FastConnectOptions? fastConnectOptions,
  }) async {
    await connectGate?.future;
    if (connectError != null) throw connectError!;
  }

  @override
  lk.LocalParticipant? get localParticipant => local;

  @override
  UnmodifiableMapView<String, lk.RemoteParticipant> get remoteParticipants =>
      UnmodifiableMapView(remotes);

  @override
  Future<void> disconnect() async => disconnects++;

  @override
  Future<bool> dispose() async {
    disposes++;
    return true;
  }
}

class _Rooms extends Fake implements RoomsRepository {
  LiveKitGrant grant = const LiveKitGrant(url: 'ws://livekit.test', token: 't', videoAllowed: true);
  Exception? error;

  @override
  Future<LiveKitGrant> livekitToken(String roomId) async {
    if (error != null) throw error!;
    return grant;
  }
}

class _Members extends RoomController {
  final sent = <(bool, bool)>[];

  @override
  RoomSession build(String roomId) => const RoomSession();

  @override
  void sendMediaState({required bool mic, required bool cam}) => sent.add((mic, cam));
}

class _Events extends Fake implements AnalyticsService {
  final sent = <(String, Map<String, dynamic>?)>[];

  @override
  void track(String name, {Map<String, dynamic>? props}) => sent.add((name, props));
}

/// The people I blocked, set by the test.
class _Blocked extends BlockedUsers {
  @override
  Future<List<Friend>> build() async => const [];

  void set(List<Friend> people) => state = AsyncData(people);
}

class _Sfx extends Fake implements SfxService {
  int reclaimed = 0;

  @override
  Future<void> reclaimSession() async => reclaimed++;
}

/// One call with everything around it faked.
class _Call {
  _Call() {
    container = ProviderContainer(
      overrides: [
        callRoomFactoryProvider.overrideWithValue((_) => room),
        roomsRepositoryProvider.overrideWithValue(rooms),
        roomControllerProvider(_roomId).overrideWith(() => members),
        sfxServiceProvider.overrideWithValue(sfx),
        analyticsProvider.overrideWithValue(events),
        blockedUsersProvider.overrideWith(() => blocked),
      ],
    );
    // Stands for the lobby, which keeps the room and its call alive while the player is in it.
    container.listen(roomControllerProvider(_roomId), (_, _) {});
    _lobby = container.listen(callControllerProvider(_roomId), (_, _) {});
  }

  final room = _Room();
  final rooms = _Rooms();
  final members = _Members();
  final sfx = _Sfx();
  final events = _Events();
  final blocked = _Blocked();
  late final ProviderContainer container;
  late final ProviderSubscription<CallState> _lobby;

  CallState get state => container.read(callControllerProvider(_roomId));
  CallController get controller => container.read(callControllerProvider(_roomId).notifier);

  Future<void> emit(lk.RoomEvent event) async {
    room.emitter.streamCtrl.add(event);
    await pumpEventQueue();
  }

  /// What the lobby does when the player leaves the room.
  Future<void> leaveRoom() async {
    _lobby.close();
    container.dispose();
    await pumpEventQueue();
  }
}

void main() {
  test('joining turns the mic on and tells the room', () async {
    final call = _Call();
    await call.controller.connect();

    expect(call.state.status, CallStatus.connected);
    expect(call.state.micOn, isTrue);
    expect(call.state.videoAllowed, isTrue);
    expect(call.state.participants.single.isLocal, isTrue);
    expect(call.members.sent, [(true, false)]);
    await call.leaveRoom();
  });

  test('leaving the room hangs up', () async {
    final call = _Call();
    await call.controller.connect();

    await call.leaveRoom();

    expect(call.room.disconnects, 1);
    expect(call.room.disposes, 1);
    expect(call.sfx.reclaimed, 1, reason: 'sounds take the audio session back');
  });

  test('leaving while the call is still connecting hangs up too', () async {
    final call = _Call();
    call.room.connectGate = Completer<void>();
    final connecting = call.controller.connect();
    await pumpEventQueue();
    expect(call.state.status, CallStatus.connecting);

    await call.leaveRoom();
    call.room.connectGate!.complete();
    await connecting;

    expect(call.room.disconnects, greaterThanOrEqualTo(1));
    expect(call.room.local.mic, isFalse, reason: 'the mic never opens after the player left');
  });

  test('hanging up resets the call and tells the room', () async {
    final call = _Call();
    await call.controller.connect();

    await call.controller.disconnect();

    expect(call.state.status, CallStatus.off);
    expect(call.state.participants, isEmpty);
    expect(call.room.disconnects, 1);
    expect(call.members.sent, [(true, false), (false, false)]);
    await call.leaveRoom();
    expect(call.room.disconnects, 1, reason: 'nothing left to hang up');
  });

  test('a camera shows once its track is subscribed, not when it is published', () async {
    final call = _Call();
    await call.controller.connect();
    final omar = _Remote('u2', 'Omar');
    final camera = _Camera('TR_cam');
    omar.cameras.add(camera);
    call.room.remotes['u2'] = omar;

    await call.emit(lk.TrackPublishedEvent(participant: omar, publication: camera));
    expect(call.state.participants.last.camOn, isTrue);
    expect(call.state.videoTracks, isEmpty, reason: 'no picture to draw yet');
    expect(call.controller.liveCameras(), isEmpty);
    final before = call.state.videoSignature;

    final track = _VideoTrack();
    camera.track = track;
    await call.emit(lk.TrackSubscribedEvent(participant: omar, publication: camera, track: track));
    expect(call.state.videoTracks, ['TR_cam']);
    expect(call.state.videoSignature, isNot(before), reason: 'the tiles rebuild');
    expect(call.controller.liveCameras(), [
      (userId: 'u2', name: 'Omar', track: track, mine: false),
    ]);

    camera.muted = true;
    await call.emit(lk.TrackMutedEvent(participant: omar, publication: camera));
    expect(call.state.videoTracks, isEmpty);
    expect(call.controller.liveCameras(), isEmpty);
    await call.leaveRoom();
  });

  test('someone I block drops out of my call at once, picture and sound', () async {
    final call = _Call();
    await call.controller.connect();
    final omar = _Remote('u2', 'Omar');
    final camera = _Camera('TR_cam')..track = _VideoTrack();
    omar.cameras.add(camera);
    call.room.remotes['u2'] = omar;
    await call.emit(
      lk.TrackSubscribedEvent(participant: omar, publication: camera, track: camera.track!),
    );
    expect(call.state.videoTracks, ['TR_cam']);

    call.blocked.set(const [Friend(id: 'u2', name: 'Omar')]);
    await pumpEventQueue();

    expect(call.state.participants.map((p) => p.identity), ['me']);
    expect(call.state.videoTracks, isEmpty);
    expect(camera.unsubscribes, 1, reason: 'their camera is no longer received');

    // Unblocked: they are back on the next refresh.
    call.blocked.set(const []);
    await pumpEventQueue();
    expect(call.state.participants.map((p) => p.identity), ['me', 'u2']);
    await call.leaveRoom();
  });

  test('everyone is listed again after a reconnect', () async {
    final call = _Call();
    await call.controller.connect();

    await call.emit(const lk.RoomReconnectingEvent());
    expect(call.state.reconnecting, isTrue);
    expect(call.state.status, CallStatus.connected);

    call.room.remotes['u2'] = _Remote('u2', 'Omar');
    await call.emit(const lk.RoomReconnectedEvent());
    expect(call.state.reconnecting, isFalse);
    expect(call.state.participants.map((p) => p.name), ['Mona', 'Omar']);
    await call.leaveRoom();
  });

  test('a mic that cannot start leaves the player listening and says why', () async {
    final call = _Call();
    call.room.local.micError = Exception('NotAllowedError');
    await call.controller.connect();

    expect(call.state.status, CallStatus.connected);
    expect(call.state.micOn, isFalse);
    expect(call.state.notice, CallNotice.micBlocked);
    expect(call.state.noticeSeq, 1);

    await call.controller.toggleMic();
    expect(call.state.micOn, isFalse);
    expect(call.state.noticeSeq, 2, reason: 'each failed tap says it again');
    await call.leaveRoom();
  });

  test('a camera that cannot start stays off and says why', () async {
    final call = _Call();
    await call.controller.connect();
    call.room.local.camError = Exception('no camera');

    await call.controller.toggleCam();

    expect(call.state.camOn, isFalse);
    expect(call.state.notice, CallNotice.cameraBlocked);
    expect(call.events.sent, isEmpty, reason: 'a camera that never started is not camera use');
    expect(call.members.sent, [(true, false)], reason: 'nothing changed for the room');
    await call.leaveRoom();
  });

  test('mic and camera toggles reach the room', () async {
    final call = _Call();
    await call.controller.connect();

    await call.controller.toggleCam();
    await call.controller.toggleMic();

    expect((call.state.micOn, call.state.camOn), (false, true));
    expect(call.members.sent, [(true, false), (true, true), (false, true)]);
    expect(call.events.sent.map((e) => e.$1), ['call_camera']);
    expect(call.events.sent.single.$2, {'on': true});
    await call.leaveRoom();
  });

  test('a host mute shows on my own toggle', () async {
    final call = _Call();
    await call.controller.connect();

    call.room.local.mic = false;
    await call.emit(const lk.ActiveSpeakersChangedEvent(speakers: []));

    expect(call.state.micOn, isFalse);
    expect(call.members.sent.last, (false, false));
    await call.leaveRoom();
  });

  test('removed by the host: the call ends and the player is told', () async {
    final call = _Call();
    await call.controller.connect();

    await call.emit(lk.RoomDisconnectedEvent(reason: lk.DisconnectReason.participantRemoved));

    expect(call.state.status, CallStatus.off);
    expect(call.state.notice, CallNotice.removed);
    expect(call.state.micOn, isFalse);
    expect(call.room.disposes, 1);
    expect(call.members.sent.last, (false, false));

    // The button is back, and joining again works.
    await call.controller.connect();
    expect(call.state.status, CallStatus.connected);
    await call.leaveRoom();
  });

  test('a lost connection ends the call and says so; a closed room says nothing', () async {
    final dropped = _Call();
    await dropped.controller.connect();
    await dropped.emit(lk.RoomDisconnectedEvent(reason: lk.DisconnectReason.unknown));
    expect(dropped.state.status, CallStatus.off);
    expect(dropped.state.notice, CallNotice.dropped);
    await dropped.leaveRoom();

    final closed = _Call();
    await closed.controller.connect();
    await closed.emit(lk.RoomDisconnectedEvent(reason: lk.DisconnectReason.roomDeleted));
    expect(closed.state.status, CallStatus.off);
    expect(closed.state.notice, isNull);
    await closed.leaveRoom();
  });

  test('a role change updates what I may publish', () async {
    final call = _Call();
    await call.controller.connect();
    expect(call.state.canPublish, isTrue);

    await call.emit(
      lk.ParticipantPermissionsUpdatedEvent(
        participant: call.room.local,
        permissions: const lk.ParticipantPermissions(canSubscribe: true),
        oldPermissions: const lk.ParticipantPermissions(canSubscribe: true, canPublish: true),
      ),
    );
    expect(call.state.canPublish, isFalse);
    expect(call.state.videoAllowed, isFalse);

    await call.emit(
      lk.ParticipantPermissionsUpdatedEvent(
        participant: call.room.local,
        permissions: const lk.ParticipantPermissions(canSubscribe: true, canPublish: true),
        oldPermissions: const lk.ParticipantPermissions(canSubscribe: true),
      ),
    );
    expect(call.state.canPublish, isTrue);
    expect(call.state.videoAllowed, isTrue);
    await call.leaveRoom();
  });

  group('an Aflam turn', () {
    const cameraOnly = lk.ParticipantPermissions(
      canSubscribe: true,
      canPublish: true,
      canPublishSources: [pb.TrackSource.CAMERA],
    );
    const everything = lk.ParticipantPermissions(canSubscribe: true, canPublish: true);

    Future<void> permit(_Call call, lk.ParticipantPermissions now) => call.emit(
      lk.ParticipantPermissionsUpdatedEvent(
        participant: call.room.local,
        permissions: now,
        oldPermissions: now == cameraOnly ? everything : cameraOnly,
      ),
    );

    test('the actor keeps the camera, loses the mic, and gets it back after', () async {
      final call = _Call();
      await call.controller.connect();
      await call.controller.toggleCam();

      // The server unpublishes the mic as it takes the permission, and the
      // app can see that first.
      call.room.local.mic = false;
      await call.emit(const lk.ActiveSpeakersChangedEvent(speakers: []));
      await permit(call, cameraOnly);
      expect(call.state.micAllowed, isFalse);
      expect(call.state.videoAllowed, isTrue);
      expect((call.state.micOn, call.state.camOn), (false, true));

      await call.controller.toggleMic();
      expect(call.room.local.mic, isFalse, reason: 'the mic button does nothing on stage');

      await permit(call, everything);
      expect(call.state.micAllowed, isTrue);
      expect(call.room.local.mic, isTrue);
      expect(call.state.micOn, isTrue);
      await call.leaveRoom();
    });

    test('a mic the player had turned off stays off after the turn', () async {
      final call = _Call();
      await call.controller.connect();
      await call.controller.toggleMic();
      expect(call.state.micOn, isFalse);

      await permit(call, cameraOnly);
      await permit(call, everything);

      expect(call.state.micAllowed, isTrue);
      expect(call.room.local.mic, isFalse);
      await call.leaveRoom();
    });

    test('joining mid-turn as the actor opens no mic until it is given back', () async {
      final call = _Call();
      call.room.local.permissions = cameraOnly;
      await call.controller.connect();

      expect(call.state.status, CallStatus.connected);
      expect(call.state.micAllowed, isFalse);
      expect(call.room.local.mic, isFalse);
      expect(call.state.notice, isNull, reason: 'not a refused microphone');

      await permit(call, everything);
      expect(call.room.local.mic, isTrue);
      await call.leaveRoom();
    });

    test('the side on stage does not hear the side that names the title', () async {
      final call = _Call();
      await call.controller.connect();
      final omar = _Remote('u2', 'Omar')..mics.add(_Mic());
      final sara = _Remote('u3', 'Sara')..mics.add(_Mic());
      call.room.remotes.addAll({'u2': omar, 'u3': sara});

      call.controller.hush({'u2'});
      expect(omar.mics.single.subscribed, isFalse);
      expect(sara.mics.single.subscribed, isTrue);
      expect(call.state.participants.map((p) => p.identity), contains('u2'));

      // Someone who joins the call while hushed is not heard either.
      omar.mics.single.subscribed = true;
      await call.emit(const lk.ActiveSpeakersChangedEvent(speakers: []));
      expect(omar.mics.single.subscribed, isFalse);

      call.controller.hush(const {});
      expect(omar.mics.single.subscribed, isTrue);
      await call.leaveRoom();
    });

    test('my voice goes to my side only, and everyone still sees me', () async {
      final call = _Call();
      await call.controller.connect();
      expect(call.room.local.permissionCalls, 0, reason: 'an ordinary call asks for nothing');
      call.room.remotes.addAll({'u2': _Remote('u2', 'Omar'), 'u3': _Remote('u3', 'Sara')});
      call.room.local.cameras.add(_LocalCamera('TR_mine'));

      call.controller.confide({'u2', 'u9'});
      // u9 is on my side and not in the call yet.
      expect(call.room.local.allowed, {
        'u2': 'all',
        'u9': 'all',
        'u3': ['TR_mine'],
      });

      // Someone who joins the call meanwhile sees me and does not hear me.
      final ali = _Remote('u4', 'Ali');
      call.room.remotes['u4'] = ali;
      await call.emit(lk.ParticipantConnectedEvent(participant: ali));
      expect(call.room.local.allowed!['u4'], ['TR_mine']);

      call.controller.confide(null);
      expect(call.room.local.allowed, isNull);
      await call.leaveRoom();
    });

    test('joining the call during a question is private from the start', () async {
      final call = _Call();
      call.room.remotes['u3'] = _Remote('u3', 'Sara');
      call.controller.confide({'u2'});
      await call.controller.connect();
      expect(call.room.local.allowed, {'u2': 'all', 'u3': <String>[]});
      await call.leaveRoom();
    });

    test('a reconnect says again who may hear me, also that everyone may', () async {
      final call = _Call();
      await call.controller.connect();
      call.controller.confide({'u2'});
      call.room.local.allowed = null;
      await call.emit(const lk.RoomReconnectedEvent());
      expect(call.room.local.allowed, {'u2': 'all'});
      call.controller.confide(null);
      // The line was down when the question closed: the server still holds it.
      call.room.local.allowed = {'u2': 'all'};
      await call.emit(const lk.RoomReconnectedEvent());
      expect(call.room.local.allowed, isNull);
      await call.leaveRoom();
    });

    test('the actor is asked for at the best layer and everyone else at the lowest', () async {
      final call = _Call();
      await call.controller.connect();
      final omar = _Remote('u2', 'Omar')..cameras.add(_Camera('TR_omar')..track = _VideoTrack());
      final sara = _Remote('u3', 'Sara')..cameras.add(_Camera('TR_sara')..track = _VideoTrack());
      call.room.remotes.addAll({'u2': omar, 'u3': sara});

      call.controller.spotlight('u2');
      expect(omar.cameras.single.qualities, [lk.VideoQuality.HIGH]);
      expect(sara.cameras.single.qualities, [lk.VideoQuality.LOW]);

      call.controller.spotlight(null);
      expect(sara.cameras.single.qualities.last, lk.VideoQuality.HIGH);
      await call.leaveRoom();
    });

    test('a player is put on camera, and on stage the camera opens at the stage height', () async {
      final call = _Call();
      call.rooms.grant = const LiveKitGrant(
        url: 'ws://livekit.test',
        token: 't',
        videoAllowed: true,
        policy: {'maxVideoHeight': 360, 'stageVideoHeight': 720},
      );

      await call.controller.setOnStage(onStage: true);
      await call.controller.ensureCamera();

      expect(call.state.status, CallStatus.connected);
      expect(call.state.camOn, isTrue);
      expect(call.room.local.cameraOptions?.params, lk.VideoParametersPresets.h720_169);

      // Already on: nothing is toggled off.
      await call.controller.ensureCamera();
      expect(call.state.camOn, isTrue);
      await call.leaveRoom();
    });
  });

  test('LiveKit off is a normal state; a failed token or connect can be retried', () async {
    ApiHttpError http(String code, int status) =>
        ApiHttpError(ErrorEnvelope(statusCode: status, code: code, message: code));

    final off = _Call()..rooms.error = http('LIVEKIT_OFF', 403);
    await off.controller.connect();
    expect(off.state.status, CallStatus.unavailable);
    expect(off.state.notice, CallNotice.unavailable);
    await off.leaveRoom();

    final refused = _Call()..rooms.error = http('LIVEKIT_JOIN_ROOM_FIRST', 404);
    await refused.controller.connect();
    expect(refused.state.status, CallStatus.failed);
    refused.rooms.error = null;
    await refused.controller.connect();
    expect(refused.state.status, CallStatus.connected);
    await refused.leaveRoom();

    final unreachable = _Call()..room.connectError = Exception('no route');
    await unreachable.controller.connect();
    expect(unreachable.state.status, CallStatus.failed);
    expect(unreachable.state.errorCode, 'LIVEKIT_CONNECT');
    expect(unreachable.room.disposes, 1);
    await unreachable.leaveRoom();
  });
}
