import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/live_match_screen.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show Difficulty;

import '../../helpers/call_count.dart';
import '../../helpers/pump_screen.dart';

/// A match the test drives, which records the host ending it.
class _Match extends MatchController {
  _Match(this.initial);

  final LiveMatchState initial;
  final ends = CallCount();

  @override
  LiveMatchState build(String matchId) => initial;

  @override
  Future<AckErr<Map<String, dynamic>>?> endGame() async {
    ends.add();
    return null;
  }

  @override
  Future<void> resync() async {}

  void set(LiveMatchState next) => state = next;
}

class _Call extends CallController {
  @override
  CallState build(String roomId) => const CallState();
}

const _party = <String, dynamic>{
  'timer': {'kind': 'perItem', 'seconds': 30},
  'party': {'enabled': true, 'hostPlays': true, 'flow': 'table'},
};
const _classic = <String, dynamic>{
  'timer': {'kind': 'perItem', 'seconds': 30},
};

LiveMatchState _running({required String host, bool party = false}) {
  final rules = party ? _party : _classic;
  const players = [Standing(userId: 'u1', name: 'Mona'), Standing(userId: 'u2', name: 'Omar')];
  return LiveMatchState(
    me: 'u1',
    hostUserId: host,
    rules: rules,
    standings: players,
    total: 2,
    started: MatchStarted(
      matchId: 'm1',
      quiz: const {'title': 'Capitals', 'itemCount': 3, 'lang': 'en'},
      mode: const {'slug': 'classic'},
      rules: rules,
      players: players,
      hostUserId: host,
    ),
    phase: PhaseInfo(
      phase: 'QUESTION',
      phaseSeq: 4,
      itemIdx: 0,
      itemCount: 3,
      endsAt: DateTime.now().add(const Duration(seconds: 25)).millisecondsSinceEpoch,
    ),
    item: const MatchItem(
      itemIdx: 0,
      item: QuizItem(
        id: 'i0',
        difficulty: Difficulty.medium,
        prompt: ItemPrompt(kind: PromptKind.text, text: 'Capital of Egypt?'),
        input: ItemInput(kind: InputKind.typed),
      ),
    ),
  );
}

/// The room's lobby, standing in: it opens the match and shows how it came back.
class _Lobby extends StatefulWidget {
  const _Lobby({required this.party});

  final bool party;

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
            final got = await Navigator.of(context).push<MatchExit>(
              MaterialPageRoute(
                builder: (_) => LiveMatchScreen(matchId: 'm1', roomId: 'r1', party: widget.party),
              ),
            );
            setState(() => exit = got?.name ?? 'null');
          },
          child: const Text('open match'),
        ),
      ],
    ),
  );
}

Future<_Match> _pump(WidgetTester tester, LiveMatchState state, {bool party = false}) async {
  final match = _Match(state);
  await pumpScreen(
    tester,
    _Lobby(party: party),
    overrides: [
      matchControllerProvider('m1').overrideWith(() => match),
      callControllerProvider('r1').overrideWith(_Call.new),
    ],
  );
  await tester.tap(find.text('open match'));
  await settle(tester);
  return match;
}

Future<void> _confirm(WidgetTester tester) async {
  expect(find.text('End the game?'), findsOneWidget);
  await tester.tap(find.widgetWithText(TextButton, 'End game'));
  await settle(tester);
}

void main() {
  testWidgets('the host ends a classic game and everyone lands back in the lobby', (tester) async {
    final match = await _pump(tester, _running(host: 'u1'));
    await tester.tap(find.byTooltip('End game'));
    await settle(tester);
    await _confirm(tester);
    expect(match.ends.value, 1);
    // The server's ABORTED with the host's id closes the match screen.
    match.set(
      match.state.copyWith(
        phase: const PhaseInfo(phase: 'ABORTED', phaseSeq: 5, itemIdx: 0, endedBy: 'u1'),
      ),
    );
    await settle(tester);
    expect(find.byType(LiveMatchScreen), findsNothing);
    expect(find.text('lobby exit: endedByHost'), findsOneWidget);
  });

  testWidgets('a player who is not the host has no way to end the game', (tester) async {
    await _pump(tester, _running(host: 'u2'));
    expect(find.byTooltip('End game'), findsNothing);
  });

  testWidgets('a game the pause timer aborted stays on its OK screen', (tester) async {
    final match = await _pump(tester, _running(host: 'u2'));
    match.set(
      match.state.copyWith(phase: const PhaseInfo(phase: 'ABORTED', phaseSeq: 5, itemIdx: 0)),
    );
    await settle(tester);
    expect(find.byType(LiveMatchScreen), findsOneWidget);
  });

  testWidgets('the party host ends the game from the menu', (tester) async {
    final match = await _pump(tester, _running(host: 'u1', party: true), party: true);
    await tester.tap(find.byTooltip('More options'));
    await settle(tester);
    await tester.tap(find.text('End game'));
    await settle(tester);
    await _confirm(tester);
    expect(match.ends.value, 1);
    match.set(
      match.state.copyWith(
        phase: const PhaseInfo(phase: 'ABORTED', phaseSeq: 5, itemIdx: 0, endedBy: 'u1'),
      ),
    );
    await settle(tester);
    expect(find.text('lobby exit: endedByHost'), findsOneWidget);
  });

  testWidgets('a party player sees no End game in the menu', (tester) async {
    await _pump(tester, _running(host: 'u2', party: true), party: true);
    await tester.tap(find.byTooltip('More options'));
    await settle(tester);
    expect(find.text('End game'), findsNothing);
    expect(find.text('Quit'), findsOneWidget);
  });
}
