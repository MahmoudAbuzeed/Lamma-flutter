import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

class _Rooms extends Mock implements RoomsRepository;

Map<String, dynamic> _request(String id, String userId, String name) => {
  'id': id,
  'user': {'id': userId, 'name': name},
  'createdAt': '2026-12-17T10:00:00.000Z',
};

Map<String, dynamic> _joinAck({
  required bool host,
  List<Map<String, dynamic>> requests = const [],
}) => {
  'ok': true,
  'snapshot': {
    'room': {'id': 'r1', 'code': '482913', 'visibility': 'PRIVATE', 'hostUserId': 'u1'},
    'players': [
      {'userId': 'u1', 'name': 'Mona', 'role': host ? 'HOST' : 'PLAYER'},
      {'userId': 'u9', 'name': 'Sara', 'role': host ? 'PLAYER' : 'HOST'},
    ],
    'me': {'role': host ? 'HOST' : 'PLAYER'},
    'joinRequests': requests,
  },
  'match': null,
};

void main() {
  late FakeGameSocket socket;
  late ProviderContainer container;
  late _Rooms rooms;

  RoomSession read() => container.read(roomControllerProvider('r1'));
  List<String> waiting() => [for (final r in read().state!.joinRequests) r.user.name];

  Future<void> join({required bool host, List<Map<String, dynamic>> requests = const []}) async {
    socket.acks['room:join'] = (_) => AckOk(_joinAck(host: host, requests: requests));
    await container.read(roomControllerProvider('r1').notifier).join();
  }

  setUp(() {
    socket = FakeGameSocket();
    rooms = _Rooms();
    container = ProviderContainer(
      overrides: [
        gameSocketProvider.overrideWithValue(socket),
        roomsRepositoryProvider.overrideWithValue(rooms),
        authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
      ],
    )..listen(roomControllerProvider('r1'), (_, _) {});
  });

  tearDown(() async {
    container.dispose();
    await socket.closeEvents();
  });

  test('the host reads the waiting list from the snapshot, oldest first', () async {
    await join(host: true, requests: [_request('q1', 'u5', 'Omar'), _request('q2', 'u6', 'Laila')]);
    expect(waiting(), ['Omar', 'Laila']);
  });

  test('a new request joins the list once, and one taken back leaves it', () async {
    await join(host: true);
    socket.push('room:join_request', {
      'roomId': 'r1',
      'request': _request('q1', 'u5', 'Omar'),
      'pending': 1,
    });
    socket.push('room:join_request', {
      'roomId': 'r1',
      'request': _request('q1', 'u5', 'Omar'),
      'pending': 1,
    });
    socket.push('room:join_request', {
      'roomId': 'other',
      'request': _request('q9', 'u7', 'Nour'),
      'pending': 1,
    });
    await flush();
    expect(waiting(), ['Omar']);

    socket.push('room:join_request_cancelled', {'roomId': 'r1', 'requestId': 'q1', 'pending': 0});
    await flush();
    expect(waiting(), isEmpty);
  });

  test('letting someone in asks the server and takes them off the list', () async {
    when(() => rooms.decideJoinRequest('r1', 'q1', approve: true)).thenAnswer((_) async {});
    await join(host: true, requests: [_request('q1', 'u5', 'Omar')]);
    await container
        .read(roomControllerProvider('r1').notifier)
        .decideJoinRequest('q1', approve: true);
    verify(() => rooms.decideJoinRequest('r1', 'q1', approve: true)).called(1);
    expect(waiting(), isEmpty);
  });

  test('a request already answered elsewhere just goes; other refusals reach the sheet', () async {
    ApiHttpError refusal(String code, int status) =>
        ApiHttpError(ErrorEnvelope.fromJson({'code': code}, fallbackStatus: status));
    when(() => rooms.decideJoinRequest('r1', 'q1', approve: false))
        .thenThrow(refusal('JOIN_REQUEST_NOT_FOUND', 404));
    when(() => rooms.decideJoinRequest('r1', 'q2', approve: false))
        .thenThrow(refusal('NOT_HOST', 403));
    await join(host: true, requests: [_request('q1', 'u5', 'Omar'), _request('q2', 'u6', 'Laila')]);
    final room = container.read(roomControllerProvider('r1').notifier);

    await room.decideJoinRequest('q1', approve: false);
    expect(waiting(), ['Laila']);
    await expectLater(room.decideJoinRequest('q2', approve: false), throwsA(isA<ApiHttpError>()));
    expect(waiting(), ['Laila']);
  });

  test('a player who becomes host reads the waiting list the last host had', () async {
    when(() => rooms.joinRequests('r1'))
        .thenAnswer((_) async => [JoinRequest.fromJson(_request('q1', 'u5', 'Omar'))]);
    await join(host: false);
    expect(read().state!.joinRequests, isEmpty);

    socket.push('room:host_changed', {'roomId': 'r1', 'hostUserId': 'u1'});
    await flush();
    await flush();
    verify(() => rooms.joinRequests('r1')).called(1);
    expect(waiting(), ['Omar']);
  });

  test('a player never reads the list', () async {
    await join(host: false);
    await container.read(roomControllerProvider('r1').notifier).refreshJoinRequests();
    verifyNever(() => rooms.joinRequests(any()));
  });

  group('LobbyRoom', () {
    test('reads what the viewer can do, unknown values as a request', () {
      LobbyAccess access(String? wire) => LobbyRoom.fromJson({'id': 'r1', 'access': ?wire}).access;
      expect(access('OPEN'), LobbyAccess.open);
      expect(access('MEMBER'), LobbyAccess.member);
      expect(access('PENDING'), LobbyAccess.pending);
      expect(access('APPROVED'), LobbyAccess.approved);
      expect(access('REJECTED'), LobbyAccess.rejected);
      expect(access('REQUEST'), LobbyAccess.request);
      expect(access('SOMETHING_NEW'), LobbyAccess.request);
      expect(access(null), LobbyAccess.request);
      expect(LobbyAccess.approved.canEnter, isTrue);
      expect(LobbyAccess.pending.canEnter, isFalse);
    });

    test('a private row carries no code, and a room state may come without one', () {
      final row = LobbyRoom.fromJson({
        'id': 'r1',
        'code': null,
        'visibility': 'PRIVATE',
        'settings': {'listed': true, 'maxPlayers': 8},
        'members': 3,
        'host': {'id': 'u9', 'name': 'Sara'},
        'access': 'REQUEST',
      });
      expect(row.code, isNull);
      expect(row.isPublic, isFalse);
      expect(row.settings.listed, isTrue);
      expect(Room.fromJson({'id': 'r1', 'code': null}).code, '');
    });
  });
}
