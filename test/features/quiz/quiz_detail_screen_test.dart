import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/theme/lamma_icons.dart';
import 'package:lamma/features/community/data/community_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/leaderboard.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/quiz/presentation/leaderboard_view.dart';
import 'package:lamma/features/quiz/presentation/quiz_detail_screen.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/quiz_card_tile.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';

class _NoFavorites extends FavoriteIds {
  @override
  Future<Set<String>> build() async => const {};
}

final _detail = QuizDetail(
  card: const QuizCard(
    id: 'q1',
    title: 'Capitals of Africa',
    description: 'Fifty-four countries, one capital each.',
    lang: 'en',
    format: QuizFormat.classic,
    difficulty: Difficulty.expert,
    itemCount: 12,
    estimatedSeconds: 120,
    plays: 42,
    ratingSum: 9,
    ratingCount: 2,
    tags: ['africa', 'fixture:x'],
    author: Author(id: 'u2', name: 'Mona', username: 'mona'),
    category: TaxonomyRef(id: 'c1', slug: 'geography', nameEn: 'Geography', icon: '🌍'),
  ),
  modes: [officialMode('classic'), officialMode('speed-run')],
  myBest: const [MyBest(modeId: 'mode-classic', bestScore: 900)],
);

const _board = Leaderboard(
  entries: [
    LeaderboardEntry(rank: 1, userId: 'a', name: 'Omar', bestScore: 1200, country: 'EG'),
    LeaderboardEntry(rank: 2, userId: 'b', name: 'Salma', bestScore: 1100),
    LeaderboardEntry(rank: 3, userId: 'c', name: 'Hana', bestScore: 1000),
    LeaderboardEntry(rank: 4, userId: 'd', name: 'Youssef', bestScore: 900),
  ],
  me: LeaderboardMe(rank: 37, bestScore: 300),
);

List<Object> _overrides() => [
  quizDetailProvider('q1').overrideWith((ref) async => _detail),
  favoriteIdsProvider.overrideWith(_NoFavorites.new),
  // Play alone in the bottom bar: the test font is too wide for it and "Play with friends".
  flagProvider(FlagKeys.party).overrideWithValue(false),
  leaderboardProvider(quizId: 'q1', modeId: 'mode-classic').overrideWith((ref) async => _board),
];

void main() {
  for (final locale in [en, arEG]) {
    testWidgets('the quiz page lays out with art, never emoji text (${locale.languageCode})', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const QuizDetailScreen(quizId: 'q1'),
        locale: locale,
        overrides: _overrides(),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Capitals of Africa'), findsOneWidget);
      expect(find.byType(QuizCover), findsOneWidget);
      expectNoEmojiText(tester);
    });
  }

  testWidgets('facts are chips with a picture or an icon and plain words', (tester) async {
    await pumpScreen(tester, const QuizDetailScreen(quizId: 'q1'), overrides: _overrides());
    for (final label in ['Type it', 'Geography', 'Expert', '12 questions', '2 min', '4.5']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('42 plays'), findsOneWidget);
    expect(find.byIcon(LammaIcons.question), findsOneWidget);
    expect(find.byIcon(LammaIcons.timer), findsOneWidget);
    expect(find.text('Mona'), findsOneWidget);
    expect(find.text('Your best'), findsOneWidget);
    expect(find.text('900'), findsOneWidget);
    expect(find.text('africa'), findsOneWidget);
    expect(find.textContaining('fixture'), findsNothing);
  });

  testWidgets('the menu lists its actions with icons; Play opens the picked mode', (tester) async {
    final nav = await pumpScreen(
      tester,
      const QuizDetailScreen(quizId: 'q1'),
      overrides: _overrides(),
    );
    await tester.tap(find.byIcon(LammaIcons.more));
    await settle(tester);
    for (final label in ['Rate this quiz', 'Add to playlist', 'Share quiz', 'Report']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expectNoEmojiText(tester);
    await tester.tapAt(const Offset(10, 400));
    await settle(tester);
    await tester.tap(find.text("Let's play!"));
    await settle(tester);
    expect(nav.single, startsWith('/quiz/q1/play?mode=classic'));
  });

  testWidgets('the author opens the creator page', (tester) async {
    final nav = await pumpScreen(
      tester,
      const QuizDetailScreen(quizId: 'q1'),
      overrides: _overrides(),
    );
    await tester.tap(find.text('Mona'));
    await settle(tester);
    expect(nav, ['/creator/mona']);
  });

  for (final locale in [en, arEG]) {
    testWidgets('the leaderboard: a podium, medals on paper rows, my place below '
        '(${locale.languageCode})', (tester) async {
      await pumpScreen(
        tester,
        const LeaderboardView(quizId: 'q1', modeId: 'mode-classic'),
        locale: locale,
        motion: MotionScale.full,
        overrides: _overrides(),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(MiniPodium), findsOneWidget);
      // On the podium and in its row.
      expect(find.text('Omar'), findsNWidgets(2));
      expect(find.text('Youssef'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('37'), findsOneWidget);
      expect(find.text('300'), findsOneWidget);
      // Silver and bronze on the podium (gold wears the crown), then the three medal rows.
      expect(
        find.byWidgetPredicate(
          (w) => w is LammaEmoji && const ['🥇', '🥈', '🥉'].contains(w.emoji),
        ),
        findsNWidgets(5),
      );
      expectNoEmojiText(tester);
    });
  }

  testWidgets('the podium keeps its columns at a large text size', (tester) async {
    await pumpScreen(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.6)),
          child: Center(child: MiniPodium(top: _board.entries.take(3).toList())),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
