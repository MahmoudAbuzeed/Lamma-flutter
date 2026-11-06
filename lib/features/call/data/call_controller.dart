import 'dart:async';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_exception.dart';
import '../../rooms/data/room_controller.dart';
import '../../rooms/data/rooms_repository.dart';
import '../../rooms/domain/room_models.dart';

part 'call_controller.freezed.dart';
part 'call_controller.g.dart';

enum CallStatus { off, connecting, connected, failed, unavailable }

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
    @Default(<CallParticipant>[]) List<CallParticipant> participants,
    String? errorCode,
  }) = _CallState;

  const CallState._();

  /// LiveKit identities are user ids.
  bool isSpeaking(String userId) {
    for (final p in participants) {
      if (p.identity == userId) return p.speaking;
    }
    return false;
  }

  /// Changes only when a camera turns on or off or someone joins or leaves,
  /// so video tiles rebuild for that and not for every speaking change.
  String get videoSignature => [
    for (final p in participants)
      if (p.camOn) '${p.isLocal ? '*' : ''}${p.identity}',
  ].join(',');
}

/// The LiveKit audio/video call of one social room. `LIVEKIT_OFF` is a normal
/// state: the UI hides the call controls and play goes on without it.
@riverpod
class CallController extends _$CallController {
  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _listener;

  @override
  CallState build(String roomId) {
    ref.onDispose(() => unawaited(disconnect()));
    return const CallState();
  }

  /// Exposes the room so video tiles can render its tracks.
  lk.Room? get room => _room;

  Future<void> connect() async {
    if (state.status == CallStatus.connecting || state.status == CallStatus.connected) return;
    state = state.copyWith(status: CallStatus.connecting, errorCode: null);
    LiveKitGrant grant;
    try {
      grant = await ref.read(roomsRepositoryProvider).livekitToken(roomId);
    } on ApiHttpError catch (e) {
      state = state.copyWith(
        status: e.isFlagOff || e.code == 'LIVEKIT_OFF' ? CallStatus.unavailable : CallStatus.failed,
        errorCode: e.code,
      );
      return;
    } on ApiException catch (e) {
      state = state.copyWith(status: CallStatus.failed, errorCode: e.code);
      return;
    }
    try {
      final room = lk.Room(
        roomOptions: lk.RoomOptions(
          adaptiveStream: grant.adaptiveStream,
          dynacast: grant.dynacast,
          defaultVideoPublishOptions: lk.VideoPublishOptions(simulcast: grant.simulcast),
          defaultCameraCaptureOptions: lk.CameraCaptureOptions(
            params: grant.maxVideoHeight >= 720
                ? lk.VideoParametersPresets.h720_169
                : lk.VideoParametersPresets.h360_169,
          ),
        ),
      );
      _room = room;
      _listener = room.createListener()
        ..on<lk.ParticipantConnectedEvent>((_) => _refresh())
        ..on<lk.ParticipantDisconnectedEvent>((_) => _refresh())
        ..on<lk.ActiveSpeakersChangedEvent>((_) => _refresh())
        ..on<lk.TrackPublishedEvent>((_) => _refresh())
        ..on<lk.TrackUnpublishedEvent>((_) => _refresh())
        ..on<lk.TrackMutedEvent>((_) => _refresh())
        ..on<lk.TrackUnmutedEvent>((_) => _refresh())
        ..on<lk.RoomDisconnectedEvent>(
          (_) => state = state.copyWith(status: CallStatus.off, participants: const []),
        );
      await room.connect(grant.url, grant.token);
      var mic = false;
      if (grant.canPublish) {
        try {
          await room.localParticipant?.setMicrophoneEnabled(true);
          mic = true;
        } catch (_) {
          // No mic permission: stay in the call as a listener.
        }
      }
      state = state.copyWith(
        status: CallStatus.connected,
        micOn: mic,
        videoAllowed: grant.videoAllowed,
        canPublish: grant.canPublish,
      );
      _refresh();
      _mirror();
    } catch (e) {
      state = state.copyWith(status: CallStatus.failed, errorCode: 'LIVEKIT_CONNECT');
      await disconnect();
    }
  }

  void _refresh() {
    final room = _room;
    if (room == null) return;
    final list = <CallParticipant>[];
    final local = room.localParticipant;
    if (local != null) {
      list.add(
        CallParticipant(
          identity: local.identity,
          name: local.name,
          speaking: local.isSpeaking,
          micOn: local.isMicrophoneEnabled(),
          camOn: local.isCameraEnabled(),
          isLocal: true,
        ),
      );
      final mic = local.isMicrophoneEnabled();
      final cam = local.isCameraEnabled();
      if (mic != state.micOn || cam != state.camOn) {
        state = state.copyWith(micOn: mic, camOn: cam);
        _mirror();
      }
    }
    for (final p in room.remoteParticipants.values) {
      list.add(
        CallParticipant(
          identity: p.identity,
          name: p.name,
          speaking: p.isSpeaking,
          micOn: p.audioTrackPublications.any((t) => !t.muted),
          camOn: p.videoTrackPublications.any((t) => !t.muted),
        ),
      );
    }
    state = state.copyWith(participants: list);
  }

  Future<void> toggleMic() async {
    final local = _room?.localParticipant;
    if (local == null || !state.canPublish) return;
    final next = !state.micOn;
    await local.setMicrophoneEnabled(next);
    state = state.copyWith(micOn: next);
    _refresh();
    _mirror();
  }

  Future<void> toggleCam() async {
    final local = _room?.localParticipant;
    if (local == null || !state.videoAllowed || !state.canPublish) return;
    final next = !state.camOn;
    await local.setCameraEnabled(next);
    state = state.copyWith(camOn: next);
    _refresh();
    _mirror();
  }

  /// Tells the room what my mic and camera are doing (`media:state`).
  void _mirror() {
    if (!ref.mounted) return;
    ref
        .read(roomControllerProvider(roomId).notifier)
        .sendMediaState(mic: state.micOn, cam: state.camOn);
  }

  Future<void> disconnect() async {
    final wasConnected = state.status == CallStatus.connected;
    await _listener?.dispose();
    _listener = null;
    final room = _room;
    _room = null;
    if (room != null) {
      await room.disconnect();
      await room.dispose();
    }
    if (!ref.mounted) return;
    state = state.copyWith(
      status: CallStatus.off,
      participants: const [],
      micOn: false,
      camOn: false,
    );
    if (wasConnected) _mirror();
  }
}
