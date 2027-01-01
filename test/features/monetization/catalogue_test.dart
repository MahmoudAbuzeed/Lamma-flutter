import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/monetization/data/store_client.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';

const _body = {
  'plans': [
    {
      'slug': 'pro',
      'name': 'Pro',
      'price': 79,
      'store': {
        'ios': {'monthly': 'pro_monthly', 'annual': 'pro_annual'},
        'android': {'monthly': 'pro:monthly'},
      },
    },
  ],
  'dayPasses': [
    {
      'slug': 'pass-3d',
      'name': 'Gathering pass, 3 days',
      'days': 3,
      'store': {
        'ios': {'oneTime': 'pass_3d'},
        'android': {'oneTime': 'pass_3d_play'},
      },
    },
  ],
  'kits': [
    {
      'slug': 'occasion-kit',
      'store': {
        'ios': {'oneTime': 'occasion_kit'},
        'android': <String, dynamic>{},
      },
    },
  ],
};

void main() {
  test('each store sells under its own product ids, and only what it has one for', () {
    expect(Catalogue.fromJson(_body).productIds, {
      'pro_monthly',
      'pro_annual',
      'pass_3d',
      'occasion_kit',
    });
    expect(Catalogue.fromJson(_body, store: 'android').productIds, {'pro:monthly', 'pass_3d_play'});
  });

  test('a server from before the kit and Google Play still has its plans', () {
    final old = Catalogue.fromJson(const {
      'plans': [
        {
          'slug': 'pro',
          'name': 'Pro',
          'price': 79,
          'store': {
            'ios': {'monthly': 'pro_monthly'},
          },
        },
      ],
    }, store: 'android');
    expect(old.kits, isEmpty);
    expect(old.productIds, isEmpty);
    expect(old.paidPlan?.slug, 'pro');
  });

  test("each platform is sent to its own store's list of subscriptions", () {
    expect(StorePlatform.ios.subscriptions.host, 'apps.apple.com');
    expect(StorePlatform.android.subscriptions.host, 'play.google.com');
  });
}
