import 'package:flutter/material.dart' hide Badge;
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/auth/presentation/auth_screen.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/monetization/presentation/plans_screen.dart';
import 'package:lamma/features/onboarding/presentation/onboarding_screen.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/profile/presentation/edit_profile_screen.dart';
import 'package:lamma/features/profile/presentation/me_tab.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/progress/domain/progress.dart';
import 'package:lamma/features/progress/presentation/badge_tile.dart';
import 'package:lamma/features/progress/presentation/progress_screens.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/features/social/domain/social_models.dart';
import 'package:lamma/features/social/presentation/friends_screen.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

class _SocialRepository extends Mock implements SocialRepository;

const _longName = 'عبد الرحمن المصري صاحب أطول اسم في الدوري';

const _badges = [
  Badge(
    slug: 'streak-30',
    name: 'Thirty days in a row without a miss',
    icon: '🔥',
    category: 'STREAK',
    maxLevel: 5,
    level: 4,
  ),
  Badge(slug: 'first-play', name: 'First play', icon: '🎮', level: 1),
  Badge(
    slug: 'host-10',
    name: 'Host ten parties',
    description: 'Open ten rooms and finish a game in each.',
    icon: '🎙️',
    category: 'LIVE',
    maxLevel: 3,
    value: 4,
    nextThreshold: 10,
  ),
  // An icon the build has no art for falls back to the glyph.
  Badge(slug: 'new', name: 'Brand new', icon: '🦄', value: 0, nextThreshold: 3),
];

final _league = LeagueStatus(
  league: League(
    tier: 'GOLD',
    weekStart: DateTime.utc(2026, 11, 16),
    size: 30,
    promoteCutoff: 2,
    demoteCutoff: 3,
    myRank: 3,
    members: const [
      LeagueMember(rank: 1, userId: 'a', name: _longName, weeklyXp: 123456),
      LeagueMember(rank: 2, userId: 'b', name: 'Salma', weeklyXp: 900),
      LeagueMember(rank: 3, userId: 'u1', name: 'Mona Adel', weeklyXp: 640, isMe: true),
      LeagueMember(rank: 4, userId: 'd', name: 'Omar', weeklyXp: 12),
    ],
  ),
);

final _levelled = Progress(
  xp: 70840,
  coins: 123456,
  level: 12,
  xpIntoLevel: 380,
  xpForNextLevel: 500,
  streak: const Streak(currentStreak: 120, playedToday: true),
  league: _league,
  badges: _badges,
  badgeCount: 2,
  badgeTotal: 140,
);

HistoryPage _history() => (
  page: Paged(
    items: [
      const PlayHistoryEntry(
        id: 'h1',
        score: 12480,
        correct: 18,
        total: 20,
        quiz: QuizCard(
          id: 'q1',
          title: 'مصري ولا سعودي؟ الأندية والمنتخبات والملاعب في كل العصور',
          format: QuizFormat.map,
          itemCount: 20,
        ),
      ),
      PlayHistoryEntry(
        id: 'h2',
        quiz: quiz('q2', title: 'Capitals of Africa'),
      ),
      const PlayHistoryEntry(id: 'h3', score: 40, correct: 1, total: 4),
    ],
  ),
  fromCache: true,
);

const _friends = [
  Friend(
    id: 'f1',
    name: _longName,
    username: 'a_very_long_username_indeed',
    xp: 1234567,
    presence: Presence(status: 'in_match'),
  ),
  Friend(id: 'f2', name: 'Salma', xp: 20),
];

const _catalogue = Catalogue(
  plans: [
    Plan(slug: 'free', name: 'Free', description: 'Everything you need to play.'),
    Plan(
      slug: 'pro',
      name: 'Lamma Pro ✨',
      price: 79,
      features: [
        'Rooms with no player limit, and video for everyone at a table of twelve',
        'Per-question stats 📈',
      ],
      monthlyProductId: 'pro_monthly',
      annualProductId: 'pro_annual',
    ),
  ],
  passes: [
    PassOffer(slug: 'pass-3d', name: 'A pass for a long weekend away', days: 3, productId: 'p3'),
    PassOffer(slug: 'pass-7d', name: '7-day pass', days: 7, productId: 'p7'),
    PassOffer(slug: 'pass-14d', name: '14-day pass', days: 14),
  ],
);

/// The store's own price text, long as a far-away currency can make it.
const _storePrices = <String, StoreProductInfo>{
  'p3': (title: 'Pass', priceText: 'EGP 1,249.99'),
  'p7': (title: 'Pass', priceText: 'EGP 2,249.99'),
  'pro_monthly': (title: 'Pro', priceText: 'EGP 3,999.99'),
  'pro_annual': (title: 'Pro', priceText: 'EGP 39,999.99'),
};

final _overrides = [
  progressProvider.overrideWith((ref) async => _levelled),
  badgesProvider.overrideWith((ref) async => _badges),
  leagueProvider.overrideWith((ref) async => _league),
  playHistoryProvider.overrideWith((ref) async => _history()),
  socialRepositoryProvider.overrideWithValue(_SocialRepository()),
  friendsProvider.overrideWith((ref) async => _friends),
  friendRequestsProvider.overrideWith((ref) async => requestsFixture),
  catalogueProvider.overrideWith((ref) async => _catalogue),
  storeOpenProvider.overrideWithValue(true),
  storeProductsProvider.overrideWith((ref) async => _storePrices),
  entitlementsProvider.overrideWith((ref) async => const Entitlements(providers: ['REVENUECAT'])),
];

/// Narrow phone width and 1.3× text, the largest scale most players use. [height] also
/// pins a short phone for screens that fill the viewport instead of scrolling.
Widget _stressed(Widget screen, {double? height}) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
    child: Align(
      alignment: Alignment.topCenter,
      child: SizedBox(width: 360, height: height, child: screen),
    ),
  ),
);

void main() {
  final screens = <String, Widget>{
    'Me with a level': _stressed(const MeTab()),
    'Badges': _stressed(const BadgesScreen()),
    'League': _stressed(const LeagueScreen()),
    'History': _stressed(const HistoryScreen()),
    'Friends': _stressed(const FriendsScreen()),
    'Plans': _stressed(const PlansScreen()),
    'Auth': _stressed(const AuthScreen(), height: 640),
    'Edit profile': _stressed(const EditProfileScreen(), height: 640),
    'Onboarding': _stressed(const OnboardingScreen(), height: 640),
  };
  for (final locale in [arEG, en]) {
    for (final MapEntry(key: name, value: screen) in screens.entries) {
      testWidgets('$name lays out without overflow (${locale.toLanguageTag()})', (tester) async {
        await pumpScreen(tester, screen, locale: locale, overrides: _overrides);
        // A RenderFlex overflow is reported as an exception; the test fails on any.
        expect(tester.takeException(), isNull);
        expectNoEmojiText(tester);
      });
    }
  }

  testWidgets('a locked badge shows its progress, on the tile and in its sheet', (tester) async {
    await pumpScreen(tester, const BadgesScreen(), overrides: _overrides);
    final locked = find.widgetWithText(BadgeTile, 'Host ten parties');
    expect(find.descendant(of: locked, matching: find.byType(LammaProgressBar)), findsOneWidget);
    final earned = find.widgetWithText(BadgeTile, 'First play');
    expect(find.descendant(of: earned, matching: find.byType(LammaProgressBar)), findsNothing);

    await tester.tap(find.text('Host ten parties'));
    await settle(tester);
    expect(find.text('Open ten rooms and finish a game in each.'), findsOneWidget);
    expect(find.text('4 / 10'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expectNoEmojiText(tester);
  });

  testWidgets('the league table marks who moves and counts weekly XP', (tester) async {
    await pumpScreen(tester, const LeagueScreen(), overrides: _overrides);
    expect(
      find.descendant(of: find.byType(GlassPane), matching: find.text('Gold')),
      findsOneWidget,
    );
    expect(find.text('#3 / 30'), findsOneWidget);
    expect(find.byIcon(LammaIcons.arrowUp), findsNWidgets(2));
    expect(find.byIcon(LammaIcons.arrowDown), findsOneWidget);
    expect(find.widgetWithText(StatChip, '640'), findsOneWidget);
  });

  testWidgets('the plans screen has one lit pane and sells at the store prices', (tester) async {
    await pumpScreen(tester, const PlansScreen(), overrides: _overrides);
    expect(find.byType(GlassPane), findsOneWidget);
    expect(find.text('EGP 1,249.99'), findsOneWidget);
    expect(find.text('EGP 3,999.99 / month'), findsOneWidget);
    expect(find.text('14-day pass'), findsNothing, reason: 'the store does not sell it');
    expect(find.text('Your plan'), findsNothing, reason: 'a free player holds no plan');
    expect(tester.takeException(), isNull);
  });
}
