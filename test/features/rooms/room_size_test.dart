import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';

void main() {
  group('roomSizeWithin', () {
    test('a plan with a limit clamps the size and refuses no limit', () {
      expect(roomSizeWithin(6, 8), 6);
      expect(roomSizeWithin(12, 8), 8);
      expect(roomSizeWithin(1, 8), 2);
      expect(roomSizeWithin(null, 8), 8);
    });

    test('a plan with no limit keeps no limit and any named size', () {
      expect(roomSizeWithin(null, null), isNull);
      expect(roomSizeWithin(12, null), 12);
      expect(roomSizeWithin(40, null), maxRoomSeats);
    });

    test('a plan limit above the largest named size stops there', () {
      expect(roomSizeWithin(20, 20), maxRoomSeats);
      expect(roomSizeWithin(null, 20), maxRoomSeats);
    });
  });

  group('wire shapes', () {
    test('room settings keep null as no limit', () {
      expect(RoomSettings.fromJson({'maxPlayers': null}).maxPlayers, isNull);
      expect(RoomSettings.fromJson({'maxPlayers': 12}).maxPlayers, 12);
      expect(const RoomSettings(maxPlayers: 6).copyWith(maxPlayers: null).maxPlayers, isNull);
    });

    test('entitlements tell a plan with no limit from an answer without the key', () {
      expect(Entitlements.fromJson({'planSlug': 'pro', 'maxPlayers': null}).maxPlayers, isNull);
      expect(Entitlements.fromJson({'planSlug': 'pro', 'maxPlayers': 12}).maxPlayers, 12);
      expect(Entitlements.fromJson({'planSlug': 'free'}).maxPlayers, 8);
      expect(const Entitlements().maxPlayers, 8);
    });
  });
}
