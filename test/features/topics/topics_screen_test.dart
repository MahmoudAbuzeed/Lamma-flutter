import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/core/theme/lamma_icons.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/bank.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/topics/presentation/topics_screen.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';

class _Discover extends Mock implements DiscoverRepository;

class _Quizzes extends Mock implements QuizRepository;

const _geography = TaxonomyRef(id: 'c1', slug: 'geography', nameEn: 'Geography', nameAr: 'جغرافيا');
const _sports = TaxonomyRef(id: 'c2', slug: 'sports', nameEn: 'Sports', nameAr: 'رياضة');

QuizCard _topic(String id, String title, TaxonomyRef category, {int pool = 320}) => QuizCard(
  id: id,
  title: title,
  lang: 'en',
  format: QuizFormat.multipleChoice,
  itemCount: pool,
  drawCount: 10,
  estimatedSeconds: 120,
  category: category,
);

final _capitals = _topic('t1', 'World capitals', _geography);
final _worldCup = _topic('t2', 'The World Cup', _sports, pool: 410);
final _africa = _topic('t3', 'Africa', _geography);

void main() {
  late _Discover discover;
  late _Quizzes quizzes;

  /// Answers the list call page by page: the first page has no cursor.
  void serve(Map<String?, Paged<QuizCard>> pages) {
    when(
      () => discover.topics(
        lang: any(named: 'lang'),
        cursor: any(named: 'cursor'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((inv) async => pages[inv.namedArguments[#cursor] as String?]!);
  }

  setUp(() {
    discover = _Discover();
    quizzes = _Quizzes();
    when(() => quizzes.bankProgress()).thenAnswer(
      (_) async => const [
        BankState(quizId: 't1', drawCount: 10, total: 320, seen: 40, rounds: 4, roundsLeft: 92),
        BankState(quizId: 't3', drawCount: 10, total: 320, seen: 320, rounds: 96, finished: true),
      ],
    );
  });

  List<Object> overrides() => [
    discoverRepositoryProvider.overrideWithValue(discover),
    quizRepositoryProvider.overrideWithValue(quizzes),
  ];

  for (final locale in [en, arEG]) {
    testWidgets('each topic shows its category and how far the player is '
        '(${locale.languageCode})', (tester) async {
      serve({
        null: Paged(items: [_capitals, _worldCup, _africa]),
      });
      await pumpScreen(tester, const TopicsScreen(), locale: locale, overrides: overrides());
      expect(tester.takeException(), isNull);
      expect(find.byType(TopicRow), findsNWidgets(3));
      // Started, never played, finished.
      expect(find.byType(LammaProgressBar), findsOneWidget);
      expect(find.byIcon(LammaIcons.checkCircle), findsOneWidget);
      expectNoEmojiText(tester);
      if (locale != en) return;
      expect(find.text('40 of 320 seen'), findsOneWidget);
      expect(find.textContaining('410 questions'), findsOneWidget);
      expect(find.text('Finished'), findsOneWidget);
      // On a chip and on the row.
      expect(find.text('Sports'), findsNWidgets(2));
      verify(
        () => discover.topics(
          lang: 'en',
          cursor: any(named: 'cursor'),
          limit: TopicsScreen.pageSize,
        ),
      ).called(1);
    });
  }

  testWidgets('a tap opens the topic', (tester) async {
    serve({
      null: Paged(items: [_capitals, _worldCup]),
    });
    final nav = await pumpScreen(tester, const TopicsScreen(), overrides: overrides());
    await tester.tap(find.text('The World Cup'));
    await settle(tester);
    expect(nav.single, '/quiz/t2');
  });

  testWidgets('a category chip narrows the list, and All brings it back', (tester) async {
    serve({
      null: Paged(items: [_capitals, _worldCup, _africa]),
    });
    await pumpScreen(tester, const TopicsScreen(), overrides: overrides());
    await tester.tap(find.widgetWithText(FilterChip, 'Sports'));
    await settle(tester);
    expect(find.byType(TopicRow), findsOneWidget);
    expect(find.text('The World Cup'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'All'));
    await settle(tester);
    expect(find.byType(TopicRow), findsNWidgets(3));
  });

  testWidgets('a chip also fetches the pages not loaded yet', (tester) async {
    serve({
      null: Paged(items: [_capitals, _worldCup], nextCursor: 'c1'),
      'c1': Paged(items: [_africa]),
    });
    await pumpScreen(tester, const TopicsScreen(), overrides: overrides());
    // The test page is tall enough that the short first page asks for the next by itself
    // only on a scroll; the chip must not wait for one.
    await tester.tap(find.widgetWithText(FilterChip, 'Geography'));
    await settle(tester);
    expect(find.text('World capitals'), findsOneWidget);
    expect(find.text('Africa'), findsOneWidget);
    expect(find.text('The World Cup'), findsNothing);
    verify(() => discover.topics(lang: 'en', cursor: 'c1', limit: TopicsScreen.pageSize)).called(1);
  });

  testWidgets('one category needs no chips', (tester) async {
    serve({
      null: Paged(items: [_capitals, _africa]),
    });
    await pumpScreen(tester, const TopicsScreen(), overrides: overrides());
    expect(find.byType(FilterChip), findsNothing);
  });

  testWidgets('the topics still list when the progress cannot be read', (tester) async {
    serve({
      null: Paged(items: [_capitals, _worldCup]),
    });
    when(() => quizzes.bankProgress()).thenThrow(const ApiNetworkError());
    await pumpScreen(tester, const TopicsScreen(), overrides: overrides());
    expect(tester.takeException(), isNull);
    expect(find.byType(TopicRow), findsNWidgets(2));
    expect(find.byType(LammaProgressBar), findsNothing);
    expect(find.textContaining('320 questions'), findsOneWidget);
  });

  testWidgets('no topics yet says so', (tester) async {
    serve({null: const Paged(items: [])});
    await pumpScreen(tester, const TopicsScreen(), overrides: overrides());
    expect(find.text('No topics yet'), findsOneWidget);
  });

  testWidgets('a long title and large text fit a narrow phone', (tester) async {
    serve({
      null: Paged(
        items: [
          _topic('t9', 'A very long topic name that keeps going well past two lines' * 2, _sports),
          _capitals,
        ],
      ),
    });
    await pumpScreen(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: const Align(
            alignment: Alignment.topCenter,
            child: SizedBox(width: 360, child: TopicsScreen()),
          ),
        ),
      ),
      locale: arEG,
      overrides: overrides(),
    );
    expect(tester.takeException(), isNull);
  });
}
