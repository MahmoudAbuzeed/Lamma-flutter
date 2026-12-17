import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/discover/domain/discover.dart';
import 'package:lamma/features/discover/presentation/discover_screens.dart';
import 'package:lamma/features/home/presentation/home_tab.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/onboarding/presentation/app_mode_chooser_screen.dart';
import 'package:lamma/features/profile/presentation/me_tab.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/presentation/create_room_screen.dart';
import 'package:lamma/features/rooms/presentation/quiz_picker_screen.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/features/studio/data/studio_repository.dart';
import 'package:lamma/features/studio/presentation/studio_tab.dart';

import '../helpers/pump_screen.dart';
import '../helpers/ui_fixtures.dart';

// Long titles and a larger text size: what overflowed on device (category tiles, rail cards).
QuizCard _long(String id, {String lang = 'ar-EG', bool premium = false}) => QuizCard(
  id: id,
  title: 'مصري ولا سعودي؟ الأندية والمنتخبات والملاعب في كل العصور',
  format: QuizFormat.map,
  plays: 12345,
  estimatedSeconds: 600,
  lang: lang,
  isPremium: premium,
);

final _feed = DiscoverFeed(
  featured: [
    _long('f1'),
    _long('f2', lang: 'en'),
  ],
  popular: [_long('p1')],
  newest: [_long('n1')],
  forYou: [_long('y1')],
);

const _categories = [
  Category(id: 'c1', slug: 'geo', name: 'Geography and capitals', icon: '🌍'),
  Category(id: 'c2', slug: 'film', name: 'Film', icon: '🎬'),
  Category(id: 'c3', slug: 'food', name: 'Food', icon: '🍲'),
  Category(id: 'c4', slug: 'music', name: 'Music', icon: '🎵'),
];

final _overrides = [
  discoverFeedProvider.overrideWith((ref) async => _feed),
  topicsPreviewProvider.overrideWith((ref) async => [_long('t1')]),
  premiumPreviewProvider.overrideWith(
    (ref) async => [_long('x1', premium: true), _long('x2', lang: 'en', premium: true)],
  ),
  categoriesProvider.overrideWith((ref) async => _categories),
  dailyProvider.overrideWith((ref) async => dailyFixture),
  progressProvider.overrideWith((ref) async => progressFixture),
  playHistoryProvider.overrideWith((ref) async => historyFixture()),
  myRoomsProvider.overrideWith((ref) async => roomsFixture),
  publicRoomsProvider.overrideWith((ref) async => const Paged(items: [])),
  friendsProvider.overrideWith((ref) async => friendsFixture),
  friendRequestsProvider.overrideWith((ref) async => requestsFixture),
  myDraftsProvider.overrideWith((ref) async => [_long('s1')]),
  entitlementsProvider.overrideWith((ref) async => const Entitlements()),
  modesProvider().overrideWith((ref) async => officialModesFixture),
];

/// Narrow phone width and 1.3× text, the largest scale most players use.
Widget _stressed(Widget screen) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
    child: Align(
      alignment: Alignment.topCenter,
      child: SizedBox(width: 360, child: screen),
    ),
  ),
);

void main() {
  // Each screen with the stored prefs it is pumped under.
  final screens = <String, (Widget, Map<String, Object>)>{
    'Home': (const HomeTab(), const {}),
    'Home, party side': (const HomeTab(), const {'app_mode': 'party'}),
    'The two doors': (const AppModeChooserScreen(), const {}),
    'Discover': (const DiscoverTab(), const {}),
    'Studio': (const StudioTab(), const {}),
    'Me': (const MeTab(), const {}),
    'Create room': (const CreateRoomScreen(), const {}),
    'Quiz picker': (const QuizPickerScreen(), const {}),
  };
  for (final locale in [arEG, en]) {
    for (final MapEntry(key: name, value: (screen, prefs)) in screens.entries) {
      testWidgets('$name lays out without overflow (${locale.toLanguageTag()})', (tester) async {
        await pumpScreen(
          tester,
          _stressed(screen),
          locale: locale,
          prefs: prefs,
          overrides: _overrides,
        );
        // A RenderFlex overflow is reported as an exception; the test fails on any.
        expect(tester.takeException(), isNull);
        expectNoEmojiText(tester);
      });
    }
  }
}
