import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/aflam/domain/aflam_models.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/call/presentation/call_widgets.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/team_play.dart';
import 'package:lamma/features/match/presentation/live_match_screen.dart';
import 'package:lamma/features/play/hud/play_hud.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';

/// The call's buttons are on every live screen, in every phase of the game,
/// on a small phone and with the keyboard up, and cover nothing.

enum _Mode {
  classic({
    'timer': {'kind': 'perItem', 'seconds': 30},
  }),
  party({
    'timer': {'kind': 'perItem', 'seconds': 30},
    'party': {'enabled': true, 'hostPlays': true, 'flow': 'table'},
  }),
  teams({
    'timer': {'kind': 'perItem', 'seconds': 30},
    'team': {'enabled': true, 'size': 2, 'answer': 'captain'},
  }),
  aflam({
    'timer': {'kind': 'perItem', 'seconds': 120},
    'team': {'enabled': true},
    'aflam': {'enabled': true, 'targetScore': 5},
  });

  const _Mode(this.rules);

  final Map<String, dynamic> rules;

  /// Every phase a player sits through, and the ones where they type.
  List<String> get phases => switch (this) {
    aflam => const ['STARTING', 'AFLAM_PICK', 'AFLAM_ACT', 'AFLAM_RESULT', 'PAUSED', 'PODIUM'],
    party => const [
      'STARTING',
      'ROUND_INTRO',
      'QUESTION',
      'LOCKED',
      'REVEAL',
      'LEADERBOARD',
      'FINALE_VOTE',
      'FINALE_WAGER',
      'PAUSED',
      'PODIUM',
      'ENDED',
    ],
    _ => const [
      'STARTING',
      'ROUND_INTRO',
      'QUESTION',
      'LOCKED',
      'REVEAL',
      'LEADERBOARD',
      'PAUSED',
      'PODIUM',
      'ENDED',
    ],
  };

  String get typingPhase => this == aflam ? 'AFLAM_ACT' : 'QUESTION';
}

const _players = [
  Standing(userId: 'u1', name: 'Mona', team: 0, score: 5),
  Standing(userId: 'u2', name: 'Omar', team: 0, score: 3),
  Standing(userId: 'u3', name: 'Sara', team: 1, score: 2),
  Standing(userId: 'u4', name: 'Ali', team: 1),
];

const _question = 'Capital of Egypt?';

MatchItem _item({required bool typed}) => MatchItem.fromJson({
  'itemIdx': 1,
  'timeLimitMs': 30000,
  'item': {
    'id': 'q1',
    'prompt': {'kind': 'text', 'text': _question},
    'input': typed
        ? {'kind': 'typed'}
        : {
            'kind': 'mcq',
            'options': [
              for (final (i, t) in ['Cairo', 'Aswan', 'Luxor', 'Giza'].indexed)
                {'id': 'o$i', 'text': t},
            ],
          },
  },
});

LiveMatchState _state(_Mode mode, String phase, {bool typed = false}) {
  final now = DateTime.now().millisecondsSinceEpoch;
  final inItem = const {'ROUND_INTRO', 'QUESTION', 'LOCKED', 'REVEAL'}.contains(phase);
  final over = const {'PODIUM', 'ENDED'}.contains(phase);
  return LiveMatchState(
    me: 'u1',
    hostUserId: 'u3',
    rules: mode.rules,
    standings: _players,
    total: _players.length,
    item: inItem ? _item(typed: typed) : null,
    reveal: phase == 'REVEAL'
        ? MatchReveal.fromJson(const {
            'itemIdx': 1,
            'correct': {'text': 'Cairo'},
            'explanation': 'On the Nile.',
            'perPlayer': <Object>[],
          })
        : null,
    podium: over ? const MatchPodium(standings: _players, xp: {'u1': 5}) : null,
    teamPlay: mode == _Mode.teams
        ? const TeamPlay(
            rows: [
              TeamRow(team: 0, captainId: 'u1', members: ['u1', 'u2']),
              TeamRow(team: 1, captainId: 'u3', members: ['u3', 'u4']),
            ],
          )
        : null,
    aflam: mode == _Mode.aflam
        ? const AflamGame(
            targetScore: 5,
            scores: [1, 2],
            turnIdx: 0,
            team: 0,
            // A teammate acts, so the player under test types a guess.
            actorUserId: 'u2',
            pickingTeam: 1,
            prepMs: 0,
            hint: AflamHint(origin: 'arab', words: 1),
            guesses: [AflamGuess(userId: 'u1', text: 'Not this one')],
            result: AflamResult(title: 'A film', kind: 'film'),
          )
        : null,
    started: MatchStarted(
      matchId: 'm1',
      mode: {'slug': mode.name},
      quiz: const {'title': 'Capitals', 'itemCount': 5, 'lang': 'en'},
      rules: mode.rules,
      players: _players,
      hostUserId: 'u3',
      itemTimeMs: 30000,
    ),
    phase: PhaseInfo(
      phase: phase,
      phaseSeq: 5,
      itemIdx: 1,
      itemCount: 5,
      startedAt: now - 20000,
      endsAt: now + 100000,
    ),
  );
}

class _Match extends MatchController {
  _Match(this.initial);

  final LiveMatchState initial;

  @override
  LiveMatchState build(String matchId) => initial;

  @override
  Future<void> resync() async {}
}

class _Call extends CallController {
  _Call(this.initial);

  final CallState initial;
  final did = <String>[];

  @override
  CallState build(String roomId) => initial;

  void set(CallState next) => state = next;

  @override
  Future<void> connect() async => did.add('join');

  @override
  Future<void> toggleMic() async => did.add('mic');

  @override
  Future<void> toggleCam() async => did.add('camera');

  @override
  Future<void> disconnect() async => did.add('leave');
}

class _Room extends RoomController {
  @override
  RoomSession build(String roomId) => const RoomSession();
}

class _Sfx extends Fake implements SfxService {
  @override
  Future<void> play(Sfx sfx, {double volume = 1, double rate = 1}) async {}
}

const _inCall = CallState(
  status: CallStatus.connected,
  micOn: true,
  canPublish: true,
  videoAllowed: true,
  participants: [
    CallParticipant(identity: 'u1', name: 'Mona', isLocal: true, micOn: true),
    CallParticipant(identity: 'u2', name: 'Omar'),
    CallParticipant(identity: 'u3', name: 'Sara'),
    CallParticipant(identity: 'u4', name: 'Ali'),
  ],
);

/// A phone: its size, the bars at its top and bottom, and its keyboard.
typedef _Phone = ({String name, Size size, double top, double bottom, double keyboard});

const _phones = <_Phone>[
  (name: 'smallest', size: Size(320, 568), top: 20, bottom: 0, keyboard: 253),
  // Android with the three-button bar.
  (name: 'small Android', size: Size(360, 640), top: 24, bottom: 48, keyboard: 270),
  (name: 'usual', size: Size(390, 844), top: 47, bottom: 34, keyboard: 336),
];

Future<_Call> _open(
  WidgetTester tester,
  LiveMatchState state,
  _Phone phone, {
  CallState call = _inCall,
  bool callsOn = true,
  bool keyboard = false,
  Locale locale = en,
}) async {
  final theCall = _Call(call);
  // The game opens once the phone has its size: pumpScreen lays out a tall page first.
  final shown = ValueNotifier(false);
  addTearDown(shown.dispose);
  await tester.pumpWidget(const SizedBox());
  await pumpScreen(
    tester,
    ValueListenableBuilder(
      valueListenable: shown,
      builder: (_, on, _) =>
          on ? const LiveMatchScreen(matchId: 'm1', roomId: 'r1') : const SizedBox(),
    ),
    locale: locale,
    overrides: [
      matchControllerProvider('m1').overrideWith(() => _Match(state)),
      callControllerProvider('r1').overrideWith(() => theCall),
      roomControllerProvider('r1').overrideWith(_Room.new),
      sfxServiceProvider.overrideWithValue(_Sfx()),
      if (!callsOn) flagProvider(FlagKeys.voiceCalls).overrideWithValue(false),
    ],
  );
  final bars = FakeViewPadding(top: phone.top * 3, bottom: phone.bottom * 3);
  tester.view
    ..physicalSize = phone.size * 3
    ..viewPadding = bars
    ..padding = bars
    ..viewInsets = FakeViewPadding.zero;
  shown.value = true;
  await settle(tester);
  if (keyboard) {
    await tester.ensureVisible(find.byType(TextField));
    await tester.showKeyboard(find.byType(TextField));
    tester.view
      ..padding = FakeViewPadding(top: phone.top * 3)
      ..viewInsets = FakeViewPadding(bottom: phone.keyboard * 3);
  }
  await settle(tester);
  return theCall;
}

Finder get _bar => find.byType(CallBar);

Finder _inBar(Finder what) => find.descendant(of: _bar, matching: what);

/// Every button of the call can be tapped, and is clear of the phone's bars
/// and its keyboard.
void _expectReachable(WidgetTester tester, _Phone phone, {required bool keyboard}) {
  final floor = phone.size.height - (keyboard ? phone.keyboard : phone.bottom);
  for (final tip in ['Mic', 'Camera', 'Leave call']) {
    final button = _inBar(find.byTooltip(tip));
    expect(button.hitTestable(), findsOneWidget, reason: tip);
    final at = tester.getRect(button);
    expect(at.top, greaterThanOrEqualTo(phone.top), reason: tip);
    expect(at.bottom, lessThanOrEqualTo(floor), reason: tip);
    expect(at.left, greaterThanOrEqualTo(0), reason: tip);
    expect(at.right, lessThanOrEqualTo(phone.size.width), reason: tip);
  }
}

void main() {
  for (final phone in _phones) {
    for (final mode in _Mode.values) {
      testWidgets('${mode.name}: every phase has the call, ${phone.name} phone', (tester) async {
        for (final phase in mode.phases) {
          final call = await _open(tester, _state(mode, phase), phone);
          expect(tester.takeException(), isNull, reason: phase);
          expect(_bar, findsOneWidget, reason: phase);
          _expectReachable(tester, phone, keyboard: false);
          await tester.tap(_inBar(find.byTooltip('Mic')));
          await tester.tap(_inBar(find.byTooltip('Camera')));
          await tester.tap(_inBar(find.byTooltip('Leave call')));
          expect(call.did, ['mic', 'camera', 'leave'], reason: phase);
        }
      });

      testWidgets('${mode.name}: typing keeps the call and the field, ${phone.name} phone', (
        tester,
      ) async {
        for (final locale in [en, arEG]) {
          await _open(
            tester,
            _state(mode, mode.typingPhase, typed: true),
            phone,
            keyboard: true,
            locale: locale,
          );
          expect(tester.takeException(), isNull);
          expect(_bar, findsOneWidget);
          final bar = tester.getRect(_bar);
          final field = find.byType(TextField);
          expect(field.hitTestable(), findsOneWidget);
          expect(bar.overlaps(tester.getRect(field)), isFalse, reason: 'the field');
          expect(bar.overlaps(tester.getRect(find.byType(TimerRing).first)), isFalse);
          for (final button in find.byType(LammaButton).evaluate()) {
            expect(bar.overlaps(tester.getRect(find.byWidget(button.widget))), isFalse);
          }
          if (locale == en) _expectReachable(tester, phone, keyboard: true);
        }
      });
    }
  }

  for (final mode in _Mode.values) {
    testWidgets('${mode.name}: out of the call, joining is one tap in every phase', (tester) async {
      for (final phase in mode.phases) {
        final call = await _open(tester, _state(mode, phase), _phones[1], call: const CallState());
        await tester.tap(_inBar(find.text('Join voice')));
        expect(call.did, ['join'], reason: phase);
        expect(find.byTooltip('Mic'), findsNothing, reason: phase);
      }
    });

    testWidgets('${mode.name}: joining is there with the keyboard up too', (tester) async {
      final call = await _open(
        tester,
        _state(mode, mode.typingPhase, typed: true),
        _phones[0],
        call: const CallState(),
        keyboard: true,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(_inBar(find.text('Join voice')));
      expect(call.did, ['join']);
    });

    testWidgets('${mode.name}: a server with no calls shows none of it', (tester) async {
      for (final keyboard in [false, true]) {
        for (final phase in keyboard ? [mode.typingPhase] : mode.phases) {
          await _open(
            tester,
            _state(mode, phase, typed: keyboard),
            _phones[0],
            callsOn: false,
            keyboard: keyboard,
          );
          expect(tester.takeException(), isNull, reason: phase);
          expect(_inBar(find.byType(LammaButton)), findsNothing, reason: phase);
          expect(find.byTooltip('Mic'), findsNothing, reason: phase);
          expect(find.byTooltip('Leave call'), findsNothing, reason: phase);
        }
      }
    });
  }

  testWidgets('a room without video has no camera button during a question', (tester) async {
    await _open(
      tester,
      _state(_Mode.party, 'QUESTION'),
      _phones[1],
      call: _inCall.copyWith(videoAllowed: false),
    );
    expect(find.byTooltip('Mic'), findsOneWidget);
    expect(find.byTooltip('Camera'), findsNothing);
    expect(find.byTooltip('Leave call'), findsOneWidget);
  });

  testWidgets('a microphone the server holds stays held; the camera is still mine', (tester) async {
    final call = await _open(
      tester,
      _state(_Mode.aflam, 'AFLAM_ACT'),
      _phones[1],
      call: _inCall.copyWith(micAllowed: false, micOn: false),
    );
    await tester.tap(find.byTooltip('Mic'), warnIfMissed: false);
    await tester.tap(find.byTooltip('Camera'));
    expect(call.did, ['camera']);
  });

  testWidgets('with the keyboard up the player still hears that joining failed', (tester) async {
    final call = await _open(
      tester,
      _state(_Mode.party, 'QUESTION', typed: true),
      _phones[0],
      call: const CallState(status: CallStatus.connecting),
      keyboard: true,
    );
    call.set(const CallState(status: CallStatus.failed));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text("Couldn't join the call"), findsOneWidget);
    expect(_inBar(find.text('Join voice')), findsOneWidget);
  });
}
