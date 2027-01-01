import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/team_play.dart';
import 'package:lamma/features/share/presentation/result_card.dart';
import 'package:lamma/features/share/presentation/share_result.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';

const _players = [
  Standing(userId: 'u1', name: 'Mona', score: 300, avatarUrl: 'https://x.test/a.png'),
  Standing(userId: 'u2', name: 'Omar', score: 500),
  Standing(userId: 'u3', name: 'Sara', score: 500),
  Standing(userId: 'u4', name: 'Ali', score: 100),
  Standing(userId: 'u5', name: 'Nour', score: 50),
  Standing(userId: 'u6', name: 'Zein', score: 20),
];

const _started = MatchStarted(
  matchId: 'm1',
  mode: {'slug': 'classic', 'name': 'Classic'},
  quiz: {'title': 'Capitals'},
);

void main() {
  Future<ResultShare> shareOf(WidgetTester tester, LiveMatchState m) async {
    late ResultShare share;
    await pumpScreen(
      tester,
      Consumer(
        builder: (context, ref, _) {
          share = shareOfMatch(context, ref, m);
          return const SizedBox();
        },
      ),
    );
    return share;
  }

  testWidgets('a match says its best five, and players level on points share a place', (
    tester,
  ) async {
    final share = await shareOf(
      tester,
      const LiveMatchState(
        started: _started,
        podium: MatchPodium(standings: _players),
      ),
    );
    expect(share.title, 'Capitals');
    expect((share as RanksShare).rows, [
      (place: 1, name: 'Omar', score: 500),
      (place: 1, name: 'Sara', score: 500),
      (place: 3, name: 'Mona', score: 300),
      (place: 4, name: 'Ali', score: 100),
      (place: 5, name: 'Nour', score: 50),
    ]);
  });

  testWidgets('a game of two sides says both scores and who won', (tester) async {
    final share = await shareOf(
      tester,
      const LiveMatchState(
        started: _started,
        teamPlay: TeamPlay(
          rows: [
            TeamRow(team: 0, name: 'Falcons', score: 4, rank: 2),
            TeamRow(team: 1, score: 7),
          ],
        ),
      ),
    );
    final sides = share as SidesShare;
    expect(sides.sides.map((s) => s.score), [4, 7]);
    expect(sides.sides.first.name, 'Falcons');
    expect(sides.winner, 1);
  });

  const long = 'اسم طويل جدا جدا جدا لا ينتهي أبدا مهما حاولت';
  const day = (emoji: '🎂', line: 'عيد ميلاد عبد الرحمن عبد العزيز الطويل جدا');
  final cards = <String, ResultShare>{
    'ranks of an occasion': RanksShare(
      title: long,
      emoji: '🎉',
      occasion: day,
      rows: [for (var i = 1; i <= 5; i++) (place: i, name: long, score: 100000 * i)],
    ),
    'sides of an occasion': const SidesShare(
      title: long,
      emoji: '🎉',
      occasion: day,
      winner: 1,
      sides: [(name: long, score: 12), (name: long, score: 120)],
    ),
    'ranks': RanksShare(
      title: long,
      emoji: '🎉',
      rows: [for (var i = 1; i <= 5; i++) (place: i, name: long, score: 100000 * i)],
    ),
    'sides': const SidesShare(
      title: long,
      emoji: '🎬',
      winner: 0,
      sides: [(name: long, score: 12), (name: long, score: 120)],
    ),
    'draw': const SidesShare(
      title: 'x',
      emoji: '🎬',
      winner: null,
      sides: [(name: 'a', score: 1), (name: 'b', score: 1)],
    ),
    'solo': SoloShare(
      title: long,
      emoji: '🌍',
      score: 123456,
      correct: 7,
      total: 20,
      marks: [for (var i = 0; i < 20; i++) i.isEven],
    ),
    'nights': RiddlesShare(
      title: long,
      emoji: '🌙',
      points: 3000,
      solved: 30,
      nights: [for (var i = 0; i < 30; i++) i.isEven],
    ),
    'board': const BoardShare(title: long, emoji: '👀', score: 123456, line: '$long $long'),
  };
  for (final MapEntry(key: name, value: share) in cards.entries) {
    for (final locale in [en, arEG]) {
      testWidgets('the picture holds long names whatever the text size: $name ($locale)', (
        tester,
      ) async {
        await pumpScreen(
          tester,
          MediaQuery.withClampedTextScaling(
            minScaleFactor: 2,
            child: Center(child: ResultCard(share: share)),
          ),
          locale: locale,
        );
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(ResultCard)), ResultCard.size);
        // It leaves the app, so nobody's picture is on it.
        expect(find.byType(UserAvatar), findsNothing);
      });
    }
  }

  testWidgets('the button sends the picture with a line and the way in', (tester) async {
    final sent = <(Uint8List, String)>[];
    await pumpScreen(
      tester,
      Builder(
        builder: (context) => ShareResultButton(
          onPressed: () => showShareResult(
            context,
            share: cards['solo']!,
            link: () async => 'https://x.test/quiz/q1',
          ),
        ),
      ),
      overrides: [
        pictureSharerProvider.overrideWithValue((png, text, _) async => sent.add((png, text))),
      ],
    );
    await tester.tap(find.byType(LammaButton));
    await settle(tester);
    expect(find.byType(ResultCard), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byType(LammaButton).last);
      for (var i = 0; i < 50 && sent.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await settle(tester);
    final (png, text) = sent.single;
    expect(png.sublist(1, 4), 'PNG'.codeUnits);
    expect(text, 'Can you beat me?\nhttps://x.test/quiz/q1');
  });
}
