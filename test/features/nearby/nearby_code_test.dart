import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/nearby/data/nearby_radio.dart';
import 'package:lamma/features/nearby/domain/nearby_code.dart';
import 'package:lamma/features/nearby/domain/nearby_room.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';

RoomState _room({
  String status = 'OPEN',
  int? seats = 8,
  bool late = true,
  List<RoomPlayer> spectators = const [],
}) => RoomState(
  room: Room(
    id: 'r1',
    code: '482913',
    status: status,
    hostUserId: 'h',
    title: '  ',
    settings: RoomSettings(maxPlayers: seats, allowLateJoin: late),
  ),
  players: const [
    RoomPlayer(userId: 'h', name: 'Omar', role: 'HOST'),
    RoomPlayer(userId: 'p', name: 'Salma'),
  ],
  spectators: spectators,
);

void main() {
  group('the code in a broadcast', () {
    test('goes out as the last six digits of a UUID and comes back the same', () {
      for (final code in ['482913', '000000', '012345']) {
        final uuid = NearbyCode.uuidFor(code)!;
        expect(uuid, matches(RegExp(r'^[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}$')));
        expect(NearbyCode.codeIn(uuid), code);
        // Android writes UUIDs in small letters.
        expect(NearbyCode.codeIn(uuid.toLowerCase()), code);
      }
    });

    test('is never anything but six digits', () {
      for (final bad in ['ABCD12', '48291', '4829133', '', '٤٨٢٩١٣', '48291 ']) {
        expect(NearbyCode.uuidFor(bad), isNull, reason: bad);
      }
      for (final bad in [
        '${NearbyCode.prefix}48291A',
        '${NearbyCode.prefix}FFFFFF',
        '${NearbyCode.prefix}48291',
        '${NearbyCode.prefix}4829133',
        '${NearbyCode.prefix}../../',
        NearbyCode.prefix,
        '180F',
        '',
        '00000000-0000-0000-0000-000000482913',
      ]) {
        expect(NearbyCode.codeIn(bad), isNull, reason: bad);
      }
    });
  });

  group('what is offered', () {
    NearbyRoom? offer(RoomState room, {String? userId = 'me'}) =>
        NearbyRoom.offer(room, code: '482913', userId: userId);

    test('an open room, with its host and how many are in it', () {
      expect(
        offer(_room()),
        const NearbyRoom(id: 'r1', code: '482913', hostName: 'Omar', players: 2),
      );
    });

    test('not a closed room, a full one, or a game that takes nobody late', () {
      expect(offer(_room(status: 'CLOSED')), isNull);
      expect(offer(_room(seats: 2)), isNull);
      expect(offer(_room(status: 'IN_MATCH', late: false)), isNull);
      expect(offer(_room(status: 'IN_MATCH')), isNotNull);
      expect(offer(_room(seats: null)), isNotNull);
    });

    test('not a room the player is in, plays, watches or hosts', () {
      expect(offer(_room(), userId: 'p'), isNull);
      expect(offer(_room(), userId: 'h'), isNull);
      expect(
        offer(
          _room(
            spectators: const [RoomPlayer(userId: 'me', name: 'Me')],
          ),
        ),
        isNull,
      );
    });
  });

  group('the channel to the phone', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const methods = MethodChannel('app.lamma/nearby');
    const found = EventChannel('app.lamma/nearby/found');

    tearDown(() {
      messenger
        ..setMockMethodCallHandler(methods, null)
        ..setMockStreamHandler(found, null);
    });

    test('a build with no native side says it cannot, and breaks nothing', () async {
      final radio = ChannelNearbyRadio();
      expect(await radio.access(NearbyUse.find), NearbyAccess.unsupported);
      expect(await radio.request(NearbyUse.share), NearbyAccess.unsupported);
      expect(await radio.share('482913'), isFalse);
      await radio.stopSharing('482913');
      await radio.openSettings(NearbyAccess.blocked);
    });

    test('a word this build does not know reads as unsupported', () async {
      messenger.setMockMethodCallHandler(methods, (_) async => 'someday');
      expect(await ChannelNearbyRadio().access(NearbyUse.find), NearbyAccess.unsupported);
    });

    test('sends the UUID, and stops only the code that is on the air', () async {
      final calls = <(String, Object?)>[];
      messenger.setMockMethodCallHandler(methods, (call) async {
        calls.add((call.method, call.arguments));
        return call.method == 'share' ? true : null;
      });
      final radio = ChannelNearbyRadio();
      expect(await radio.share('ABCD12'), isFalse);
      expect(calls, isEmpty);
      expect(await radio.share('482913'), isTrue);
      expect(await radio.share('111111'), isTrue);
      // The room before it lets go late: the new one stays on.
      await radio.stopSharing('482913');
      await radio.stopSharing('111111');
      expect(calls, [
        ('share', '${NearbyCode.prefix}482913'),
        ('share', '${NearbyCode.prefix}111111'),
        ('stopSharing', null),
      ]);
    });

    test('hears only codes, whatever else is in the air', () async {
      Object? asked;
      messenger.setMockStreamHandler(
        found,
        MockStreamHandler.inline(
          onListen: (arguments, events) {
            asked = arguments;
            events
              ..success('180f')
              ..success(null)
              ..success('${NearbyCode.prefix}48291A')
              ..success('${NearbyCode.prefix}482913'.toLowerCase())
              ..endOfStream();
          },
        ),
      );
      expect(await ChannelNearbyRadio().codes.toList(), ['482913']);
      expect(asked, NearbyCode.prefix);
    });
  });
}
