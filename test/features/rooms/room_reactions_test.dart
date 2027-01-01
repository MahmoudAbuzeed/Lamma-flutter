import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/domain/room_reaction.dart';
import 'package:lamma/features/rooms/presentation/room_reactions_view.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

class _Room extends RoomController {
  _Room({this.allowed = true});

  final bool allowed;

  @override
  RoomSession build(String roomId) => RoomSession(
    status: RoomStatus.joined,
    state: RoomState(
      room: Room(
        id: 'r1',
        code: '123456',
        settings: RoomSettings(reactions: allowed),
      ),
      players: const [
        RoomPlayer(userId: 'u1', name: 'Mona Adel', role: 'HOST'),
        RoomPlayer(userId: 'u2', name: 'Omar'),
        RoomPlayer(userId: 'u3', name: 'Sara', connected: false),
      ],
      spectators: const [RoomPlayer(userId: 'u4', name: 'Ali', role: 'SPECTATOR')],
    ),
  );
}

class _NoCall extends CallController {
  @override
  CallState build(String roomId) => const CallState();
}

class _SoundOff extends SoundEnabled {
  @override
  bool build() => false;
}

void main() {
  late FakeGameSocket socket;

  setUp(() => socket = FakeGameSocket());

  Future<void> pump(
    WidgetTester tester, {
    bool flag = true,
    bool allowed = true,
    Set<String> blocked = const {},
    MotionScale motion = MotionScale.off,
  }) => pumpScreen(
    tester,
    const ReactionLayer(
      roomId: 'r1',
      child: Column(
        children: [
          Expanded(child: Center(child: Text('the question'))),
          RoomBar(roomId: 'r1'),
        ],
      ),
    ),
    socket: socket,
    motion: motion,
    overrides: [
      roomControllerProvider('r1').overrideWith(() => _Room(allowed: allowed)),
      callControllerProvider('r1').overrideWith(_NoCall.new),
      flagProvider(FlagKeys.reactions).overrideWithValue(flag),
      blockedIdsProvider.overrideWithValue(blocked),
      soundEnabledProvider.overrideWith(_SoundOff.new),
    ],
  );

  Future<void> thrown(WidgetTester tester, Map<String, dynamic> data) async {
    socket.push('room:reaction', {'roomId': 'r1', ...data});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  /// The layer's emoji: the button has a tomato of its own.
  Finder landed(ReactionKind kind) => find.descendant(
    of: find.byWidgetPredicate((w) => w.runtimeType.toString() == '_Thrown'),
    matching: find.byWidgetPredicate((w) => w is LammaEmoji && w.emoji == kind.emoji),
  );

  Future<void> letGo(WidgetTester tester) => tester.pump(ReactionLayer.shownFor);

  test('what is thrown is read from the wire; a kind this build lacks is nothing', () {
    final r = RoomReaction.tryParse({'userId': 'u2', 'kind': 'heart', 'toUserId': 'u1'})!;
    expect((r.userId, r.kind, r.toUserId), ('u2', ReactionKind.heart, 'u1'));
    expect(RoomReaction.tryParse({'userId': 'u2', 'kind': 'shoe'}), isNull);
    expect(RoomReaction.tryParse({'kind': 'heart'}), isNull);
  });

  testWidgets('a throw goes to the whole room, or to the player picked', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(ReactButton.openKey));
    await settle(tester);
    // Everyone who can get it: not me, and not who is away.
    expect(find.byKey(ReactButton.targetKey('u2')), findsOneWidget);
    expect(find.byKey(ReactButton.targetKey('u4')), findsOneWidget);
    expect(find.byKey(ReactButton.targetKey('u1')), findsNothing);
    expect(find.byKey(ReactButton.targetKey('u3')), findsNothing);

    await tester.tap(find.byKey(ReactButton.throwKey(ReactionKind.zaghrouta)));
    await tester.pump();
    await tester.tap(find.byKey(ReactButton.targetKey('u2')));
    await tester.pump();
    // The tray stays up for another, and remembers who it was for.
    await tester.tap(find.byKey(ReactButton.throwKey(ReactionKind.tomato)));
    await tester.pump();
    expect(socket.payloadsOf('room:react'), [
      {'roomId': 'r1', 'kind': 'zaghrouta'},
      {'roomId': 'r1', 'kind': 'tomato', 'toUserId': 'u2'},
    ]);
  });

  testWidgets('what arrives lands with who threw it at whom, then goes', (tester) async {
    await pump(tester);
    await thrown(tester, {'userId': 'u2', 'kind': 'tomato', 'toUserId': 'u1'});
    expect(landed(ReactionKind.tomato), findsOneWidget);
    expect(find.text('Omar'), findsOneWidget);
    expect(find.text('At you'), findsOneWidget);
    expect(find.text('the question').hitTestable(), findsOneWidget);
    await letGo(tester);
    expect(landed(ReactionKind.tomato), findsNothing);

    await thrown(tester, {'userId': 'u1', 'kind': 'heart'});
    expect(landed(ReactionKind.heart), findsOneWidget);
    expect(find.text('Mona Adel'), findsOneWidget);
    await letGo(tester);
  });

  testWidgets('a burst shows a few at once and lets the rest go', (tester) async {
    await pump(tester, motion: MotionScale.full);
    for (var i = 0; i < 6; i++) {
      await thrown(tester, {'userId': 'u2', 'kind': 'laugh'});
    }
    expect(landed(ReactionKind.laugh), findsNWidgets(ReactionLayer.maxShown));
    await letGo(tester);
    await letGo(tester);
    expect(landed(ReactionKind.laugh), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nothing from someone I blocked, or from another room', (tester) async {
    await pump(tester, blocked: {'u2'});
    await thrown(tester, {'userId': 'u2', 'kind': 'tomato'});
    await thrown(tester, {'userId': 'u4', 'kind': 'tomato', 'roomId': 'r2'});
    expect(landed(ReactionKind.tomato), findsNothing);
    await tester.tap(find.byKey(ReactButton.openKey));
    await settle(tester);
    expect(find.byKey(ReactButton.targetKey('u2')), findsNothing);
  });

  for (final (name, flag, allowed) in [
    ('the server has it off', false, true),
    ('the host turned it off', true, false),
  ]) {
    testWidgets('no button and nothing shown while $name', (tester) async {
      await pump(tester, flag: flag, allowed: allowed);
      expect(find.byKey(ReactButton.openKey), findsNothing);
      await thrown(tester, {'userId': 'u2', 'kind': 'tomato'});
      expect(landed(ReactionKind.tomato), findsNothing);
    });
  }
}
