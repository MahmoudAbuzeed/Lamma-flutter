import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/room_lobby_screen.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';

class _Room extends RoomController {
  _Room(this.settings);

  final RoomSettings settings;
  final patches = <Map<String, dynamic>>[];

  @override
  RoomSession build(String roomId) => RoomSession(
    status: RoomStatus.joined,
    state: RoomState(
      room: Room(id: 'r1', code: 'ABCD12', settings: settings),
      players: const [
        RoomPlayer(userId: 'u1', name: 'Mona Adel', role: 'HOST'),
        RoomPlayer(userId: 'u2', name: 'Omar'),
      ],
      me: const {'role': 'HOST'},
    ),
  );

  @override
  Future<bool> join({String? code, String? inviteCode}) async => true;

  @override
  Future<AckErr<Map<String, dynamic>>?> updateSettings(Map<String, dynamic> patch) async {
    patches.add(patch);
    return null;
  }
}

class _Call extends CallController {
  @override
  CallState build(String roomId) => const CallState();
}

void main() {
  Future<_Room> lobby(
    WidgetTester tester, {
    required RoomSettings settings,
    required Future<Entitlements> plan,
    Locale locale = en,
  }) async {
    final room = _Room(settings);
    await pumpScreen(
      tester,
      const RoomLobbyScreen(roomId: 'r1'),
      locale: locale,
      overrides: [
        roomControllerProvider('r1').overrideWith(() => room),
        callControllerProvider('r1').overrideWith(_Call.new),
        entitlementsProvider.overrideWith((ref) => plan),
      ],
    );
    return room;
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Room settings'));
    await settle(tester);
  }

  testWidgets('a room with seats shows how many are taken', (tester) async {
    await lobby(
      tester,
      settings: const RoomSettings(maxPlayers: 8),
      plan: Future.value(const Entitlements()),
    );
    expect(find.text('2 / 8'), findsOneWidget);
  });

  testWidgets('a room with no limit shows only the count', (tester) async {
    await lobby(
      tester,
      settings: const RoomSettings(),
      plan: Future.value(const Entitlements(maxPlayers: null)),
    );
    expect(find.text('2'), findsOneWidget);
    expect(find.textContaining('2 /'), findsNothing);
  });

  for (final locale in [en, arEG]) {
    testWidgets('the host keeps a room with no limit, audio-only (${locale.toLanguageTag()})', (
      tester,
    ) async {
      final room = await lobby(
        tester,
        settings: const RoomSettings(),
        plan: Future.value(const Entitlements(planSlug: 'pro', maxPlayers: null)),
        locale: locale,
      );
      await tester.pump();
      await tester.tap(find.byIcon(LammaIcons.tune));
      await settle(tester);
      expect(tester.takeException(), isNull);
      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.max, 13);
      expect(slider.value, 13);
      expect(tester.widget<Switch>(find.byType(Switch).first).onChanged, isNull);

      await tester.tap(find.byType(LammaButton).last);
      await settle(tester);
      expect(room.patches.single.containsKey('maxPlayers'), isTrue);
      expect(room.patches.single['maxPlayers'], isNull);
      expect(room.patches.single.containsKey('videoEnabled'), isFalse);
    });
  }

  testWidgets('a plan with a limit pulls a bigger room back to it', (tester) async {
    final room = await lobby(
      tester,
      settings: const RoomSettings(maxPlayers: 12, videoEnabled: true),
      plan: Future.value(const Entitlements()),
    );
    await tester.pump();
    await openSettings(tester);
    expect(find.text('Your plan allows up to 8 players'), findsOneWidget);
    expect(tester.widget<Slider>(find.byType(Slider)).max, 8);
    expect(find.text('No limit'), findsNothing);

    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(room.patches.single, containsPair('maxPlayers', 8));
    expect(room.patches.single, containsPair('videoEnabled', true));
  });

  testWidgets('while the plan is loading, a room with no limit still offers it', (tester) async {
    await lobby(tester, settings: const RoomSettings(), plan: Completer<Entitlements>().future);
    await openSettings(tester);
    expect(find.text('No limit'), findsOneWidget);
    expect(find.text('Rooms with no player limit are audio-only'), findsOneWidget);

    await tester.drag(find.byType(Slider), const Offset(-600, 0));
    await settle(tester);
    expect(find.text('No limit'), findsNothing);
    expect(find.text('Rooms with no player limit are audio-only'), findsNothing);
  });
}
