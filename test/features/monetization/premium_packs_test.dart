import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/errors/error_presenter.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/theme/lamma_icons.dart';
import 'package:lamma/features/community/data/community_repository.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/discover/domain/discover.dart';
import 'package:lamma/features/monetization/data/store_client.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/monetization/presentation/paywall.dart';
import 'package:lamma/features/monetization/presentation/premium_gate.dart';
import 'package:lamma/features/monetization/presentation/premium_mark.dart';
import 'package:lamma/features/party_packs/data/party_packs.dart';
import 'package:lamma/features/play/presentation/play_screen.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/quiz/presentation/quiz_detail_screen.dart';
import 'package:lamma/features/rooms/presentation/quiz_picker_screen.dart';
import 'package:lamma/features/studio/data/studio_repository.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/widgets/quiz_card_tile.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_store_client.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';

const _card = QuizCard(
  id: 'q1',
  title: 'Capitals of Africa',
  lang: 'en',
  format: QuizFormat.classic,
  itemCount: 12,
  estimatedSeconds: 120,
  isPremium: true,
  author: Author(id: 'lamma', name: 'Lamma'),
);

/// The pack as the server answers a plan that does not open it, and one that does.
final _locked = QuizDetail(card: _card, modes: [officialMode('classic')], locked: true);
final _open = QuizDetail(card: _card, modes: [officialMode('classic')]);

const _free = Entitlements();
const _freeOffered = Entitlements(providers: ['REVENUECAT']);
const _pro = Entitlements(planSlug: 'pro', capabilities: {Capability.premiumPacks: true});

const _catalogue = Catalogue(
  plans: [
    Plan(slug: 'free', name: 'Free'),
    Plan(slug: 'pro', name: 'Pro', price: 79, monthlyProductId: 'pro_monthly'),
  ],
);

/// Answers the plan it holds, which a test changes as an admin or a purchase would.
class _Server extends Fake implements SubscriptionRepository {
  _Server(this.plan);

  Entitlements plan;

  @override
  Future<Entitlements> me() async => plan;

  @override
  Future<Entitlements> sync() async => plan;

  @override
  Future<Catalogue> catalogue() async => _catalogue;
}

class _NoFavorites extends FavoriteIds {
  @override
  Future<Set<String>> build() async => const {};
}

class _Repo extends Mock implements QuizRepository;

class _SoundOff extends SoundEnabled {
  @override
  bool build() => false;
}

ApiHttpError _refused() => ApiHttpError(
  ErrorEnvelope.fromJson(const {
    'code': 'PREMIUM_REQUIRED',
    'message': 'This is a premium pack: upgrade to Pro to play it.',
  }, fallbackStatus: 403),
);

void main() {
  test('a card says it is premium, and a locked pack comes with its card and nothing to play', () {
    final json = <String, dynamic>{
      'id': 'q1',
      'title': 'Capitals of Africa',
      'format': 'CLASSIC',
      'isPremium': true,
      'itemCount': 12,
      'locked': true,
      'doc': null,
      'answerKeys': null,
      'modes': <dynamic>[],
      'myBest': null,
      'preload': <dynamic>[],
      'bank': null,
    };
    final locked = QuizDetail.fromJson(json);
    expect(locked.card.isPremium, isTrue);
    expect(locked.locked, isTrue);
    expect(locked.doc, isNull);
    expect(locked.myBest, isEmpty);
    expect(locked.topicFinished, isFalse);
    // A server that says nothing about either is one from before premium packs.
    final old = QuizDetail.fromJson(
      {...json}
        ..remove('locked')
        ..remove('isPremium'),
    );
    expect(old.locked, isFalse);
    expect(old.card.isPremium, isFalse);
  });

  group('the mark on a cover', () {
    Future<void> cover(WidgetTester tester, QuizCard card, Object plan) => pumpScreen(
      tester,
      Center(child: QuizCardTile(card: card)),
      overrides: [plan],
    );

    testWidgets('is a lock for a plan that does not open premium packs', (tester) async {
      await cover(tester, _card, subscriptionRepositoryProvider.overrideWithValue(_Server(_free)));
      expect(tester.takeException(), isNull);
      expect(find.byIcon(LammaIcons.lock), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Premium, locked'),
        findsOneWidget,
      );
    });

    testWidgets('is a crown for a plan that opens them', (tester) async {
      await cover(tester, _card, subscriptionRepositoryProvider.overrideWithValue(_Server(_pro)));
      expect(find.byIcon(LammaIcons.crown), findsOneWidget);
      expect(find.byIcon(LammaIcons.lock), findsNothing);
    });

    testWidgets('is never a lock on a guess: a crown until the plan is read', (tester) async {
      final never = Completer<Entitlements>();
      await cover(tester, _card, entitlementsProvider.overrideWith((ref) => never.future));
      expect(find.byIcon(LammaIcons.crown), findsOneWidget);
      expect(find.byIcon(LammaIcons.lock), findsNothing);
    });

    testWidgets('is not on a pack that is not premium', (tester) async {
      await cover(
        tester,
        _card.copyWith(isPremium: false),
        subscriptionRepositoryProvider.overrideWithValue(_Server(_free)),
      );
      expect(find.byType(PremiumMark), findsNothing);
    });
  });

  group('the page of a premium pack', () {
    List<Object> page(_Server server, {FakeStoreClient? store, int Function()? reads}) => [
      quizDetailProvider('q1')
          .overrideWith((ref) async => reads == null || reads() == 0 ? _locked : _open),
      favoriteIdsProvider.overrideWith(_NoFavorites.new),
      flagProvider(FlagKeys.rooms).overrideWithValue(true),
      flagProvider(FlagKeys.party).overrideWithValue(true),
      subscriptionRepositoryProvider.overrideWithValue(server),
      if (store != null) storeClientProvider.overrideWithValue(store),
    ];

    for (final locale in [en, arEG]) {
      testWidgets('shows its card and no way to play to a plan that does not open it '
          '(${locale.languageCode})', (tester) async {
        final nav = await pumpScreen(
          tester,
          const QuizDetailScreen(quizId: 'q1'),
          locale: locale,
          overrides: page(_Server(_free)),
        );
        expect(tester.takeException(), isNull);
        expectNoEmojiText(tester);
        expect(find.text('Capitals of Africa'), findsOneWidget);
        expect(find.byType(PremiumLockedPanel), findsOneWidget);
        // Alone or with friends: the host's plan would be asked the same.
        expect(find.widgetWithIcon(LammaButton, LammaIcons.play), findsNothing);
        expect(find.widgetWithIcon(LammaButton, LammaIcons.togetherActive), findsNothing);
        expect(nav, isEmpty);
        if (locale != en) return;
        expect(find.text('This one is premium'), findsOneWidget);
        // The store is closed to this account: nothing about a plan or a price.
        expect(find.text('It is not open to your account yet.'), findsOneWidget);
        expect(find.text('Unlock premium'), findsNothing);
        expect(find.textContaining('Subscribe'), findsNothing);
      });
    }

    testWidgets('offers the paywall while the store is open to the account', (tester) async {
      await pumpScreen(
        tester,
        const QuizDetailScreen(quizId: 'q1'),
        overrides: page(_Server(_freeOffered), store: FakeStoreClient()),
      );
      expect(find.textContaining('Subscribe to open it'), findsOneWidget);
      await tester.tap(find.text('Unlock premium'));
      await settle(tester);
      expect(find.byType(Paywall), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('is read again, and plays, once the plan opens premium packs', (tester) async {
      final server = _Server(_free);
      var reads = 0;
      await pumpScreen(
        tester,
        const QuizDetailScreen(quizId: 'q1'),
        overrides: page(server, reads: () => reads++),
      );
      expect(find.byType(PremiumLockedPanel), findsOneWidget);
      server.plan = _pro;
      ProviderScope.containerOf(tester.element(find.byType(QuizDetailScreen)))
          .invalidate(entitlementsProvider);
      await settle(tester);
      expect(find.byType(PremiumLockedPanel), findsNothing);
      expect(find.widgetWithIcon(LammaButton, LammaIcons.play), findsOneWidget);
    });
  });

  testWidgets('a pack read while it was locked is read again once the plan opens premium packs, '
      'and again when it stops, whatever screen is up', (tester) async {
    final server = _Server(_free);
    final repo = _Repo();
    when(() => repo.detail('q1')).thenAnswer((_) async => server.plan == _pro ? _open : _locked);
    late WidgetRef page;
    await pumpScreen(
      tester,
      Consumer(
        builder: (context, ref, _) {
          page = ref..listen(premiumPacksRefreshProvider, (_, _) {});
          final pack = ref.watch(quizDetailProvider('q1')).value;
          return Center(child: Text(pack == null ? 'reading' : 'locked: ${pack.locked}'));
        },
      ),
      overrides: [
        subscriptionRepositoryProvider.overrideWithValue(server),
        quizRepositoryProvider.overrideWithValue(repo),
      ],
    );
    expect(find.text('locked: true'), findsOneWidget);

    server.plan = _pro;
    page.invalidate(entitlementsProvider);
    await settle(tester);
    expect(find.text('locked: false'), findsOneWidget);

    server.plan = _free;
    page.invalidate(entitlementsProvider);
    await settle(tester);
    expect(find.text('locked: true'), findsOneWidget);
  });

  testWidgets('a play of a locked pack says it is premium, never that something broke', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      const PlayScreen(quizId: 'q1', modeRef: 'classic'),
      overrides: [
        quizDetailProvider('q1').overrideWith((ref) async => _locked),
        quizRepositoryProvider.overrideWithValue(_Repo()),
        soundEnabledProvider.overrideWith(_SoundOff.new),
        subscriptionRepositoryProvider.overrideWithValue(_Server(_free)),
      ],
    );
    expect(tester.takeException(), isNull);
    expect(find.text('This one is premium'), findsOneWidget);
    expect(find.textContaining('Something went wrong'), findsNothing);
  });

  group('picking a pack for a room', () {
    /// A button that asks whether [card] may be hosted, and keeps the answer.
    Future<bool?> ask(
      WidgetTester tester,
      QuizCard card,
      Object plan, {
      Duration wait = Duration.zero,
    }) async {
      bool? allowed;
      await pumpScreen(
        tester,
        Consumer(
          builder: (context, ref, _) => Center(
            child: TextButton(
              onPressed: () async => allowed = await ensurePremiumPack(context, ref, card),
              child: const Text('pick'),
            ),
          ),
        ),
        overrides: [plan],
      );
      await tester.tap(find.text('pick'));
      await tester.pump(wait);
      await settle(tester);
      return allowed;
    }

    testWidgets('a premium pack is not for a host whose plan does not open it', (tester) async {
      final plan = subscriptionRepositoryProvider.overrideWithValue(_Server(_free));
      expect(await ask(tester, _card, plan), isFalse);
      expect(find.text('This one is premium, and not open to your account yet.'), findsOneWidget);
    });

    testWidgets('it is for a host whose plan opens it, and for its own maker', (tester) async {
      final pro = subscriptionRepositoryProvider.overrideWithValue(_Server(_pro));
      expect(await ask(tester, _card, pro), isTrue);
      final free = subscriptionRepositoryProvider.overrideWithValue(_Server(_free));
      const mine = Author(id: 'u1', name: 'Mona Adel');
      expect(await ask(tester, _card.copyWith(author: mine), free), isTrue);
      expect(await ask(tester, _card.copyWith(isPremium: false), free), isTrue);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a plan that cannot be read lets it through: the server decides', (tester) async {
      final plan = entitlementsProvider.overrideWith((ref) async => throw const ApiNetworkError());
      // The wait for a plan is bounded, however long the read keeps being tried.
      expect(await ask(tester, _card, plan, wait: const Duration(seconds: 5)), isTrue);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('the picker keeps a refused pack on the list', (tester) async {
      final nav = await pumpScreen(
        tester,
        const QuizPickerScreen(forParty: true),
        overrides: [
          myDraftsProvider.overrideWith((ref) async => const <QuizCard>[]),
          partyPacksProvider.overrideWith((ref) async => const <QuizCard>[]),
          premiumPicksProvider(formats: partyFormatsQuery)
              .overrideWith((ref) async => const [_card]),
          categoriesProvider.overrideWith((ref) async => const <Category>[]),
          topPlayersPacksProvider(formats: partyFormatsQuery)
              .overrideWith((ref) async => const <QuizCard>[]),
          subscriptionRepositoryProvider.overrideWithValue(_Server(_free)),
        ],
      );
      // On the section's title and on the pack's cover.
      expect(find.byIcon(LammaIcons.lock), findsNWidgets(2));
      await tester.tap(find.text('Capitals of Africa'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(QuizPickerScreen), findsOneWidget);
      expect(find.text('This one is premium, and not open to your account yet.'), findsOneWidget);
      expect(nav, isEmpty);
    });
  });

  testWidgets('a refusal for a premium pack is worded by the app, with no plan named', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showError(context, _refused()),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await settle(tester);
    expect(find.text('This one is premium, and not open to your account yet.'), findsOneWidget);
    expect(find.textContaining('Pro'), findsNothing);
    expect(_refused().isUpgrade, isTrue);
  });
}
