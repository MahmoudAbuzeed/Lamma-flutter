import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Discover extends Mock implements DiscoverRepository;

QuizCard _card(String id) => QuizCard(id: id, title: id, format: QuizFormat.classic);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every party pack comes first, however new, then the most played topics', () async {
    SharedPreferences.setMockInitialValues({});
    final discover = _Discover();
    when(
      () => discover.tagged(
        'party',
        lang: any(named: 'lang'),
        limit: any(named: 'limit'),
        bank: false,
        premium: false,
      ),
    ).thenAnswer((_) async => [_card('films-from-emoji'), _card('films-from-photos')]);
    when(
      () => discover.tagged(
        'party',
        lang: any(named: 'lang'),
        limit: any(named: 'limit'),
        bank: true,
        premium: false,
      ),
    ).thenAnswer((_) async => [_card('topic-1')]);
    final c = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(await Prefs.load()),
        discoverRepositoryProvider.overrideWithValue(discover),
      ],
    );
    addTearDown(c.dispose);

    final packs = await c.read(partyPacksProvider.future);

    expect(packs.map((p) => p.id), ['films-from-emoji', 'films-from-photos', 'topic-1']);
    // The packs are asked for apart, so a new one is never crowded out by the topics, and
    // without the premium ones, which have a section of their own.
    verify(
      () => discover.tagged(
        'party',
        lang: any(named: 'lang'),
        limit: 50,
        bank: false,
        premium: false,
      ),
    ).called(1);
  });
}
