import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/aflam/domain/aflam_models.dart';
import 'package:lamma/features/aflam/presentation/aflam_match_view.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/call/presentation/call_widgets.dart';
import 'package:lamma/features/call/presentation/stage_video.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/shared/audio/sfx_service.dart';

import '../../helpers/call_count.dart';
import '../../helpers/pump_screen.dart';

const _rules = <String, dynamic>{
  'timer': {'kind': 'perItem', 'seconds': 120},
  'team': {'enabled': true},
  'aflam': {'enabled': true, 'targetScore': 5},
};

/// Mona (u1, the player under test) and Omar are red; Sara and Ali are blue.
const _players = [
  Standing(userId: 'u1', name: 'Mona', team: 0),
  Standing(userId: 'u2', name: 'Omar', team: 0),
  Standing(userId: 'u3', name: 'Sara', team: 1),
  Standing(userId: 'u4', name: 'Ali', team: 1),
];

const _title = 'الكيف';
const _secret = AflamSecret(title: _title, turnIdx: 0, origin: 'arab', pickedBy: 'u3');
const _hint = AflamHint(origin: 'arab', words: 1);

/// Six titles on offer, as the side that names one gets them.
final _titles = [
  for (var i = 1; i <= 6; i++) AflamTitle(id: 't$i', title: 'Title $i', origin: 'arab'),
];

/// A turn where [actor] is on stage for side [team].
AflamGame _game({
  int team = 0,
  String actor = 'u1',
  List<int> scores = const [1, 2],
  AflamSecret? secret,
  AflamHint? hint,
  List<AflamTitle> suggestions = const [],
  int reshufflesLeft = 0,
  List<AflamGuess> guesses = const [],
  AflamResult? result,
}) => AflamGame(
  targetScore: 5,
  scores: scores,
  turnIdx: 0,
  team: team,
  actorUserId: actor,
  pickingTeam: 1 - team,
  prepMs: 0,
  secret: secret,
  hint: hint,
  suggestions: suggestions,
  reshufflesLeft: reshufflesLeft,
  guesses: guesses,
  result: result,
);

LiveMatchState _state(
  String phase,
  AflamGame game, {
  String host = 'u3',
  bool spectating = false,
  MatchPodium? podium,
}) {
  final now = DateTime.now().millisecondsSinceEpoch;
  return LiveMatchState(
    me: 'u1',
    hostUserId: host,
    rules: _rules,
    standings: _players,
    spectating: spectating,
    podium: podium,
    aflam: game,
    started: MatchStarted(
      matchId: 'm1',
      mode: const {'slug': 'aflam'},
      rules: _rules,
      players: _players,
      hostUserId: host,
      itemTimeMs: 120000,
    ),
    phase: PhaseInfo(
      phase: phase,
      phaseSeq: 5,
      itemIdx: 0,
      startedAt: now - 20000,
      endsAt: now + 100000,
    ),
  );
}

/// What the fake server answers, set by a test.
class _Replies {
  String pick = 'picked';
  String? pickReason;
  String guess = 'wrong';
}

/// A match the test owns, which records what the player sends.
class _Match extends MatchController {
  _Match(this.initial);

  final LiveMatchState initial;
  final picks = <({String? titleId, String? title, String? kind, String? origin})>[];
  final guesses = <String>[];
  final overrides = <bool>[];
  final corrects = CallCount();
  final passes = CallCount();
  final suggests = CallCount();
  final replies = _Replies();

  @override
  LiveMatchState build(String matchId) => initial;

  void set(LiveMatchState next) => state = next;

  @override
  Future<void> resync() async {}

  @override
  Future<AckErr<Map<String, dynamic>>?> endGame() async => null;

  @override
  Future<String> aflamSuggest() async {
    suggests.add();
    return 'ok';
  }

  @override
  Future<({String status, String? reason})> aflamPick({
    String? titleId,
    String? title,
    String? kind,
    String? origin,
  }) async {
    picks.add((titleId: titleId, title: title, kind: kind, origin: origin));
    return (status: replies.pick, reason: replies.pickReason);
  }

  @override
  Future<({String status, String? reason})> aflamGuess(String text) async {
    guesses.add(text);
    return (status: replies.guess, reason: null);
  }

  @override
  Future<String> aflamCorrect({String? userId}) async {
    corrects.add();
    return 'ok';
  }

  @override
  Future<String> aflamPass() async {
    passes.add();
    return 'ok';
  }

  @override
  Future<String> aflamOverride({required bool guessed}) async {
    overrides.add(guessed);
    return 'ok';
  }
}

/// The call, recording what the game asks of it.
class _Call extends CallController {
  _Call([this.initial = const CallState()]);

  final CallState initial;
  final hushed = <Set<String>>[];
  final spotlights = <String?>[];
  final stage = <bool>[];
  final cameras = CallCount();
  final joins = CallCount();

  @override
  CallState build(String roomId) => initial;

  @override
  void hush(Set<String> userIds) => hushed.add(userIds);

  @override
  void spotlight(String? userId) => spotlights.add(userId);

  @override
  Future<void> setOnStage({required bool onStage}) async => stage.add(onStage);

  @override
  Future<void> ensureCamera() async => cameras.add();

  @override
  Future<void> connect() async => joins.add();
}

class _Room extends RoomController {
  @override
  RoomSession build(String roomId) => const RoomSession();
}

class _Sfx extends Fake implements SfxService {
  final played = <Sfx>[];

  @override
  Future<void> play(Sfx sfx, {double volume = 1, double rate = 1}) async => played.add(sfx);
}

const _inCall = CallState(
  status: CallStatus.connected,
  micOn: true,
  camOn: true,
  videoAllowed: true,
  canPublish: true,
);

/// The room's lobby, standing in: it opens the game and shows how it came back.
class _Lobby extends StatefulWidget {
  const _Lobby({required this.stressed});

  final bool stressed;

  @override
  State<_Lobby> createState() => _LobbyState();
}

class _LobbyState extends State<_Lobby> {
  String exit = 'none';

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('lobby exit: $exit'),
        TextButton(
          onPressed: () async {
            const screen = AflamMatchView(matchId: 'm1', roomId: 'r1');
            final got = await Navigator.of(context).push<MatchExit>(
              MaterialPageRoute(
                builder: (context) => widget.stressed
                    ? MediaQuery(
                        data: MediaQuery.of(context)
                            .copyWith(textScaler: const TextScaler.linear(1.3)),
                        child: const Align(
                          alignment: Alignment.topCenter,
                          child: SizedBox(width: 360, height: 640, child: screen),
                        ),
                      )
                    : screen,
              ),
            );
            setState(() => exit = got?.name ?? 'null');
          },
          child: const Text('open game'),
        ),
      ],
    ),
  );
}

void main() {
  Future<(_Match, _Call, _Sfx)> open(
    WidgetTester tester,
    LiveMatchState state, {
    CallState call = _inCall,
    Locale locale = en,
    bool stressed = false,
  }) async {
    final match = _Match(state);
    final theCall = _Call(call);
    final sfx = _Sfx();
    await pumpScreen(
      tester,
      _Lobby(stressed: stressed),
      locale: locale,
      overrides: [
        matchControllerProvider('m1').overrideWith(() => match),
        callControllerProvider('r1').overrideWith(() => theCall),
        roomControllerProvider('r1').overrideWith(_Room.new),
        sfxServiceProvider.overrideWithValue(sfx),
      ],
    );
    await tester.tap(find.text('open game'));
    await settle(tester);
    return (match, theCall, sfx);
  }

  group('naming the title', () {
    testWidgets('the other side picks one of six for the actor', (tester) async {
      final (match, call, _) = await open(
        tester,
        // Sara acts for blue, so Mona's side names the title.
        _state('AFLAM_PICK', _game(team: 1, actor: 'u3', suggestions: _titles, reshufflesLeft: 3)),
      );
      expect(find.text('Pick a title for Sara'), findsOneWidget);
      for (final t in _titles) {
        expect(find.text(t.title), findsOneWidget);
      }
      expect(find.text('Film · Arab'), findsNWidgets(6));
      // Mona's side talks freely: nobody is hushed for it.
      expect(call.hushed.last, isEmpty);

      await tester.tap(find.text('Title 3'));
      await settle(tester);
      expect(match.picks.single, (titleId: 't3', title: null, kind: null, origin: null));

      await tester.tap(find.text('Other titles (3)'));
      await settle(tester);
      expect(match.suggests.value, 1);
      expectNoEmojiText(tester);
    });

    testWidgets('a title of their own goes with what it is; a refusal says why', (tester) async {
      final (match, _, _) = await open(
        tester,
        _state('AFLAM_PICK', _game(team: 1, actor: 'u3', suggestions: _titles)),
      );
      match.replies
        ..pick = 'refused'
        ..pickReason = 'policy';
      // No reshuffle left: the button is there and does nothing.
      await tester.tap(find.text('Other titles (0)'));
      await tester.pump();
      expect(match.suggests.value, 0);

      await tester.tap(find.text('Write your own'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), '  مدرسة المشاغبين ');
      await tester.pump();
      await tester.tap(find.text('Play'));
      await tester.tap(find.text('Arab').last);
      await tester.pump();
      await tester.tap(find.text('Send it to the actor'));
      await settle(tester);

      expect(match.picks.single, (
        titleId: null,
        title: 'مدرسة المشاغبين',
        kind: 'play',
        origin: 'arab',
      ));
      expect(find.text('This title is not allowed here'), findsOneWidget);
    });

    testWidgets('the actor waits, is not shown the titles, and does not hear them agreed', (
      tester,
    ) async {
      final (_, call, _) = await open(tester, _state('AFLAM_PICK', _game()));
      expect(find.text('You act next. They are choosing your title…'), findsOneWidget);
      expect(find.text('Write your own'), findsNothing);
      expect(call.hushed.last, {'u3', 'u4'});
      expect(call.stage.last, isFalse);
    });

    testWidgets('the actor with no camera on is asked for it', (tester) async {
      final (_, call, _) = await open(
        tester,
        _state('AFLAM_PICK', _game()),
        call: const CallState(),
      );
      await tester.tap(find.text('Join with camera'));
      await tester.pump();
      expect(call.cameras.value, 1);
    });

    testWidgets('a teammate of the actor waits and does not hear the title either', (tester) async {
      final (_, call, _) = await open(tester, _state('AFLAM_PICK', _game(actor: 'u2')));
      expect(find.text('Omar acts next. The other team is choosing the title…'), findsOneWidget);
      expect(call.hushed.last, {'u3', 'u4'});
    });

    testWidgets('a spectator reads who names a title for whom', (tester) async {
      final (_, call, _) = await open(
        tester,
        _state('AFLAM_PICK', _game(actor: 'u2'), spectating: true),
      );
      expect(find.text('Blue team is choosing a title for Omar'), findsOneWidget);
      expect(call.hushed.last, isEmpty);
    });
  });

  group('on stage', () {
    testWidgets('the actor reads the title, is the big picture, and ends the turn two ways', (
      tester,
    ) async {
      final (match, call, _) = await open(
        tester,
        _state('AFLAM_ACT', _game(secret: _secret, hint: _hint)),
      );
      expect(find.text(_title), findsOneWidget);
      expect(find.text('Your title'), findsOneWidget);
      expect(find.text('Film · Arab'), findsOneWidget);
      expect(find.text('Act it. Not a word!'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      // The stage draws the actor; the small faces leave the actor out.
      expect(tester.widget<StageVideo>(find.byType(StageVideo)).userId, 'u1');
      expect(tester.widget<VideoStrip>(find.byType(VideoStrip)).exceptUserId, 'u1');
      expect(call.stage.last, isTrue);
      expect(call.spotlights.last, 'u1');
      expect(call.hushed.last, isEmpty);

      await tester.tap(find.text('They said it'));
      await settle(tester);
      expect(match.corrects.value, 1);

      await tester.tap(find.text('Pass'));
      await settle(tester);
      expect(find.text('Give this turn up?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Pass'));
      await settle(tester);
      expect(match.passes.value, 1);
      expectNoEmojiText(tester);
    });

    testWidgets('the hand signals are a tap away for the actor', (tester) async {
      await open(tester, _state('AFLAM_ACT', _game(secret: _secret, hint: _hint)));
      await tester.tap(find.text('Hand signals'));
      await settle(tester);
      expect(find.text('Signals people use'), findsOneWidget);
      expect(find.textContaining('How many words'), findsOneWidget);
      expectNoEmojiText(tester);
    });

    testWidgets('a teammate never sees the title: a hint, a field, and the wrong guesses', (
      tester,
    ) async {
      final (match, call, _) = await open(
        tester,
        _state(
          'AFLAM_ACT',
          _game(
            actor: 'u2',
            hint: _hint,
            guesses: const [AflamGuess(userId: 'u1', text: 'الكيت كات')],
          ),
        ),
      );
      expect(find.text(_title), findsNothing);
      expect(find.text('Film · Arab · 1 word'), findsOneWidget);
      expect(find.text('Mona: الكيت كات'), findsOneWidget);
      expect(find.text('They said it'), findsNothing);
      expect(tester.widget<StageVideo>(find.byType(StageVideo)).userId, 'u2');
      expect(call.stage.last, isFalse);
      expect(call.spotlights.last, 'u2');

      await tester.enterText(find.byType(TextField), ' الباشا تلميذ ');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await settle(tester);
      expect(match.guesses, ['الباشا تلميذ']);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);

      // An empty field sends nothing.
      await tester.tap(find.byTooltip('Send the guess'));
      await settle(tester);
      expect(match.guesses, hasLength(1));
    });

    testWidgets('a guess the server refuses stays in the field and says so', (tester) async {
      final (match, _, _) = await open(
        tester,
        _state('AFLAM_ACT', _game(actor: 'u2', hint: _hint)),
      );
      match.replies.guess = 'refused';
      await tester.enterText(find.byType(TextField), 'something');
      await tester.tap(find.byTooltip('Send the guess'));
      await settle(tester);
      expect(find.text('That cannot be sent'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'something');
    });

    testWidgets('the side that named the title watches with it in hand', (tester) async {
      await open(
        tester,
        _state('AFLAM_ACT', _game(team: 1, actor: 'u3', secret: _secret, hint: _hint)),
      );
      expect(find.text('The title on stage'), findsOneWidget);
      expect(find.text(_title), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('They said it'), findsNothing);
    });

    testWidgets('a spectator sees what the guessers see and cannot guess', (tester) async {
      await open(tester, _state('AFLAM_ACT', _game(actor: 'u2', hint: _hint), spectating: true));
      expect(find.text(_title), findsNothing);
      expect(find.text('Film · Arab · 1 word'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('outside the call the stage says how to see it', (tester) async {
      final (_, call, _) = await open(
        tester,
        _state('AFLAM_ACT', _game(actor: 'u2', hint: _hint)),
        call: const CallState(),
      );
      expect(find.text('Join the call to see the stage'), findsOneWidget);
      // The stage's own button, above the call bar's.
      await tester.tap(find.text('Join voice').first);
      await tester.pump();
      expect(call.joins.value, 1);
    });

    testWidgets('the actor whose camera is off is told nobody sees them', (tester) async {
      final (_, call, _) = await open(
        tester,
        _state('AFLAM_ACT', _game(secret: _secret, hint: _hint)),
        call: _inCall.copyWith(camOn: false),
      );
      expect(find.text('Your camera is off: nobody can see you'), findsOneWidget);
      await tester.tap(find.text('Turn on camera'));
      await tester.pump();
      expect(call.cameras.value, 1);
    });
  });

  group('the result', () {
    const guessed = AflamResult(
      title: _title,
      kind: 'film',
      origin: 'arab',
      source: 'list',
      pickedBy: 'u3',
      outcome: 'guessed',
      guessedBy: 'u2',
      ms: 30000,
    );

    testWidgets('everyone reads the title and how the turn ended', (tester) async {
      final (_, call, sfx) = await open(
        tester,
        _state('AFLAM_RESULT', _game(actor: 'u2', scores: const [2, 2], result: guessed)),
      );
      expect(find.text('They got it!'), findsOneWidget);
      expect(find.text(_title), findsOneWidget);
      expect(find.text('Red team · Omar said it'), findsOneWidget);
      expect(find.text('Named by Sara'), findsOneWidget);
      // Not the host: no way to change the result.
      expect(find.text('Counted wrong?'), findsNothing);
      expect(call.spotlights.last, isNull);
      expect(sfx.played, isEmpty, reason: 'the cue belongs to the change of phase');
      expectNoEmojiText(tester);
    });

    testWidgets('the host flips a turn that was counted wrong', (tester) async {
      final (match, _, _) = await open(
        tester,
        _state(
          'AFLAM_RESULT',
          _game(actor: 'u2', result: guessed),
          host: 'u1',
        ),
      );
      await tester.tap(find.text('They did not get it'));
      await settle(tester);
      expect(match.overrides, [false]);

      match.set(
        _state(
          'AFLAM_RESULT',
          _game(
            actor: 'u2',
            result: guessed.copyWith(outcome: 'timeout', guessedBy: null, corrected: true),
          ),
          host: 'u1',
        ),
      );
      await settle(tester);
      expect(find.text('Time is up'), findsOneWidget);
      expect(find.text('The host put the result right'), findsOneWidget);
      await tester.tap(find.text('They did get it'));
      await settle(tester);
      expect(match.overrides, [false, true]);
    });

    testWidgets('a skipped turn has no title and nothing to correct', (tester) async {
      await open(
        tester,
        _state(
          'AFLAM_RESULT',
          _game(
            actor: 'u2',
            result: const AflamResult(outcome: 'forfeit'),
          ),
          host: 'u1',
        ),
      );
      expect(find.text('The turn was skipped'), findsOneWidget);
      expect(find.text('Counted wrong?'), findsNothing);
    });

    testWidgets('a turn that ends plays its cue once', (tester) async {
      final (match, _, sfx) = await open(
        tester,
        _state('AFLAM_ACT', _game(actor: 'u2', hint: _hint)),
      );
      match.set(_state('AFLAM_RESULT', _game(actor: 'u2', result: guessed)));
      await settle(tester);
      expect(sfx.played, [Sfx.correct]);
    });
  });

  group('the end', () {
    final over = _game(scores: const [3, 5]).copyWith(
      winnerTeam: 1,
      turns: const [
        AflamTurnRecord(turnIdx: 0, team: 0, actorUserId: 'u1', title: _title, outcome: 'guessed'),
        AflamTurnRecord(
          turnIdx: 1,
          team: 1,
          actorUserId: 'u3',
          title: 'Titanic',
          outcome: 'timeout',
        ),
      ],
    );
    const podium = MatchPodium(
      standings: _players,
      awards: [MatchAward(key: 'best_actor', userId: 'u3', name: 'Sara', value: 2)],
      xp: {'u1': 20, 'u3': 60},
    );

    testWidgets('the winning side, the score, the awards and every title', (tester) async {
      await open(tester, _state('PODIUM', over, podium: podium));
      expect(find.text('Blue team wins!'), findsOneWidget);
      expect(find.text('+20'), findsOneWidget);
      expect(find.text('Best actor'), findsOneWidget);
      expect(find.text(_title), findsOneWidget);
      expect(find.text('Titanic'), findsOneWidget);
      // Only the host starts the next game.
      expect(find.text('Play again'), findsNothing);

      await tester.tap(find.text('Back to the room'));
      await settle(tester);
      expect(find.text('lobby exit: null'), findsOneWidget);
      expectNoEmojiText(tester);
    });

    testWidgets('the host starts another game with the same sides', (tester) async {
      await open(tester, _state('PODIUM', over, podium: podium, host: 'u1'));
      await tester.tap(find.text('Play again'));
      await settle(tester);
      expect(find.text('lobby exit: again'), findsOneWidget);
    });
  });

  testWidgets('the countdown says which side goes first and which one I am on', (tester) async {
    await open(tester, _state('STARTING', const AflamGame(firstTeam: 1, targetScore: 5)));
    expect(find.text('Blue team goes on stage first'), findsOneWidget);
    expect(find.text('You are on the Red team'), findsOneWidget);
  });

  testWidgets('both scores and the target stay on top', (tester) async {
    await open(tester, _state('AFLAM_ACT', _game(actor: 'u2', hint: _hint)));
    expect(find.bySemanticsLabel('Red team: 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Blue team: 2'), findsOneWidget);
    expect(find.byTooltip('First to 5'), findsOneWidget);
  });

  final screens = <String, LiveMatchState>{
    'pick': _state(
      'AFLAM_PICK',
      _game(team: 1, actor: 'u3', suggestions: _titles, reshufflesLeft: 3),
    ),
    'actor': _state('AFLAM_ACT', _game(secret: _secret, hint: _hint)),
    'guesser': _state(
      'AFLAM_ACT',
      _game(
        actor: 'u2',
        hint: _hint,
        guesses: const [AflamGuess(userId: 'u1', text: 'الكيت كات')],
      ),
    ),
    'result': _state(
      'AFLAM_RESULT',
      _game(
        actor: 'u2',
        result: const AflamResult(
          title: 'مدرسة المشاغبين',
          kind: 'play',
          origin: 'arab',
          pickedBy: 'u3',
          outcome: 'guessed',
          guessedBy: 'u2',
        ),
      ),
      host: 'u1',
    ),
  };
  for (final MapEntry(key: name, value: state) in screens.entries) {
    for (final locale in [arEG, en]) {
      testWidgets('$name fits a small phone with large text ($locale)', (tester) async {
        await open(tester, state, locale: locale, stressed: true);
        expect(tester.takeException(), isNull);
        expectNoEmojiText(tester);
      });
    }
  }
}
