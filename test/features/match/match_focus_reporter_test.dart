import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/match_focus_reporter.dart';

import '../../helpers/pump_screen.dart';

/// A match that records what the reporter tells it and answers as told.
class _Match extends MatchController {
  _Match({this.party = false, this.counts = true});

  final bool party;
  final bool counts;
  final reports = <(bool, int)>[];

  @override
  LiveMatchState build(String matchId) => LiveMatchState(
    me: 'u1',
    standings: const [
      Standing(userId: 'u1', name: 'Mona'),
      Standing(userId: 'u2', name: 'Karim'),
    ],
    rules: party
        ? const {
            'party': {'enabled': true},
          }
        : const {},
  );

  void othersLeft(Set<String> ids) => state = state.copyWith(leftApp: ids);

  @override
  Future<bool> appFocus({required bool focused, int awayMs = 0}) async {
    reports.add((focused, awayMs));
    return counts;
  }
}

Future<_Match> _pump(WidgetTester tester, _Match match) async {
  await pumpScreen(
    tester,
    const MatchFocusReporter(matchId: 'm1', child: SizedBox()),
    overrides: [matchControllerProvider('m1').overrideWith(() => match)],
  );
  return match;
}

Future<void> _to(WidgetTester tester, List<AppLifecycleState> states) async {
  for (final s in states) {
    tester.binding.handleAppLifecycleStateChanged(s);
    await tester.pump();
  }
}

const _away = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
const _back = [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed];

void main() {
  testWidgets('a call banner or Control Center is not leaving the app', (tester) async {
    final match = await _pump(tester, _Match());
    await _to(tester, [AppLifecycleState.inactive, AppLifecycleState.resumed]);
    expect(match.reports, isEmpty);
  });

  testWidgets('leaving and coming back are reported, and a lost question is said', (tester) async {
    final match = await _pump(tester, _Match());
    await _to(tester, _away);
    expect(match.reports, [(false, 0)]);
    await _to(tester, _back);
    await tester.pump();
    expect(match.reports.length, 2);
    expect(match.reports.last.$1, isTrue);
    expect(match.reports.last.$2, greaterThanOrEqualTo(0));
    expect(find.text('You left the app, so this question is lost.'), findsOneWidget);
  });

  testWidgets('a party says the table can see it', (tester) async {
    await _pump(tester, _Match(party: true));
    await _to(tester, [..._away, ..._back]);
    await tester.pump();
    expect(
      find.text(
        'You left the app during the question. Everyone can see that, and the host decides.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('leaving when it costs nothing says nothing', (tester) async {
    await _pump(tester, _Match(counts: false));
    await _to(tester, [..._away, ..._back]);
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('the others are told who left the app, once per question', (tester) async {
    final match = await _pump(tester, _Match(party: true));
    match.othersLeft({'u2'});
    await tester.pump();
    expect(find.text('Karim left the app during the question. The host decides.'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.byType(SizedBox).first)).clearSnackBars();
    await tester.pumpAndSettle();
    // The same news again (a snapshot after a reconnect) is not repeated.
    match.othersLeft({'u2'});
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a scored match says the question is lost to them; your own leaving is not news', (
    tester,
  ) async {
    final match = await _pump(tester, _Match());
    match.othersLeft({'u1'});
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
    match.othersLeft({'u1', 'u2'});
    await tester.pump();
    expect(find.text('Karim left the app during the question and loses it.'), findsOneWidget);
  });
}
