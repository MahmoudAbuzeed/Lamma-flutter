import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/studio/data/studio_repository.dart';
import 'package:lamma/features/studio/presentation/quiz_analytics_screen.dart';

import '../../helpers/pump_screen.dart';

const _stats = <String, dynamic>{
  'lifetime': <String, dynamic>{'plays': 12},
  'window': <String, dynamic>{'plays': 3, 'avgScore': 70},
  'series': <dynamic>[],
  'items': [
    {'prompt': 'Capital of Egypt?', 'correctRate': 82},
  ],
};

void main() {
  group('entitlements', () {
    test('launch perks are read from the server and change nothing but the wording', () {
      final e = Entitlements.fromJson({
        'planSlug': 'free',
        'capabilities': {'biggerRooms': true, 'creatorAnalytics': true, 'videoHd': false},
        'maxPlayers': null,
        'launchPerks': ['biggerRooms', 'creatorAnalytics'],
      });
      expect(e.maxPlayers, isNull);
      expect(e.has(Capability.biggerRooms), isTrue);
      expect(e.isLaunchPerk(Capability.biggerRooms), isTrue);
      expect(e.isLaunchPerk(Capability.creatorAnalytics), isTrue);
      expect(e.isLaunchPerk('videoHd'), isFalse);
    });

    test('a server that sends no launch perks means none', () {
      final e = Entitlements.fromJson({'planSlug': 'pro', 'maxPlayers': null});
      expect(e.launchPerks, isEmpty);
      expect(const Entitlements().launchPerks, isEmpty);
    });
  });

  group('creator stats', () {
    Future<void> pump(WidgetTester tester, Entitlements plan) => pumpScreen(
      tester,
      const QuizAnalyticsScreen(quizId: 'q1'),
      overrides: [
        quizAnalyticsProvider('q1').overrideWith((ref) async => _stats),
        entitlementsProvider.overrideWith((ref) async => plan),
      ],
    );

    testWidgets('say they are free for now while they are a launch perk', (tester) async {
      await pump(tester, const Entitlements(launchPerks: [Capability.creatorAnalytics]));
      expect(find.text('Per-question stats are free for now'), findsOneWidget);
      expect(find.textContaining('Pro'), findsNothing);
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);
    });

    testWidgets('say nothing for a plan that owns them', (tester) async {
      await pump(
        tester,
        const Entitlements(planSlug: 'pro', capabilities: {Capability.creatorAnalytics: true}),
      );
      expect(find.text('Capital of Egypt?'), findsOneWidget);
      expect(find.textContaining('free for now'), findsNothing);
    });
  });

  // On iOS a plan may only be bought through the App Store.
  test('nothing in the app opens a hosted checkout, and one file alone talks to the store SDK', () {
    final sources = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart') && !f.path.contains('/l10n/gen/'));
    final checkout = <String>[];
    final sdk = <String>[];
    for (final f in sources) {
      final text = f.readAsStringSync();
      if (text.contains('/subscription/checkout') || text.contains('checkoutUrl')) {
        checkout.add(f.path);
      }
      if (text.contains('package:purchases_flutter')) sdk.add(f.path);
    }
    expect(checkout, isEmpty, reason: 'a hosted checkout page is not allowed in an iOS build');
    expect(sdk, ['lib/features/monetization/data/revenuecat_store_client.dart']);
  });

  test('every way into the plans screen is behind the store being open', () {
    final router = File('lib/core/router/app_router.dart').readAsStringSync();
    expect(
      router,
      contains('redirect: (_, _) => ref.read(storeOpenProvider) ? null : Routes.home'),
    );
    final settings = File('lib/features/profile/presentation/settings_screen.dart')
        .readAsStringSync();
    final row = settings.indexOf('context.push(Routes.plans)');
    expect(row, greaterThan(0));
    expect(settings.substring(0, row).lastIndexOf('if (storeOpen)'), greaterThan(row - 300));
  });
}
