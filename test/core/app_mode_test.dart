import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/app_mode/app_mode_controller.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A container over the device's stored prefs, as bootstrap builds it.
Future<ProviderContainer> _container() async {
  final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(await Prefs.load())]);
  addTearDown(c.dispose);
  return c;
}

String _flags(Map<String, bool> flags) => FeatureFlags(flags).toCache();

void main() {
  test('nothing is chosen on a new device: solo for now, and the doors are owed', () async {
    SharedPreferences.setMockInitialValues({});
    final c = await _container();
    expect(c.read(appModeControllerProvider), isNull);
    expect(c.read(partyAvailableProvider), isTrue);
    expect(c.read(effectiveAppModeProvider), AppMode.solo);
    expect(c.read(appModeChoiceNeededProvider), isTrue);
  });

  test('a choice is followed at once and survives a restart', () async {
    SharedPreferences.setMockInitialValues({});
    final first = await _container();
    await first.read(appModeControllerProvider.notifier).set(AppMode.party);
    expect(first.read(effectiveAppModeProvider), AppMode.party);
    expect(first.read(appModeChoiceNeededProvider), isFalse);

    final restarted = await _container();
    expect(restarted.read(appModeControllerProvider), AppMode.party);
    expect(restarted.read(appModeChoiceNeededProvider), isFalse);
  });

  test('the state changes before the write lands, so a redirect that follows sees it', () async {
    SharedPreferences.setMockInitialValues({});
    final c = await _container();
    final write = c.read(appModeControllerProvider.notifier).set(AppMode.party);
    expect(c.read(appModeChoiceNeededProvider), isFalse);
    await write;
  });

  test('a stored value this build does not know counts as no choice', () async {
    SharedPreferences.setMockInitialValues({'app_mode': 'teams'});
    final c = await _container();
    expect(c.read(appModeControllerProvider), isNull);
    expect(c.read(appModeChoiceNeededProvider), isTrue);
  });

  test('with rooms and Showdown both off there is no party side and nothing to ask', () async {
    SharedPreferences.setMockInitialValues({
      'app_mode': 'party',
      'flags_cache': _flags({FlagKeys.rooms: false, FlagKeys.showdown: false}),
    });
    final c = await _container();
    expect(c.read(partyAvailableProvider), isFalse);
    expect(c.read(effectiveAppModeProvider), AppMode.solo);
    expect(c.read(appModeChoiceNeededProvider), isFalse);
    // The stored choice is kept for the day the features come back.
    expect(c.read(appModeControllerProvider), AppMode.party);
  });

  test('either rooms or Showdown alone keeps the party side', () async {
    for (final off in [FlagKeys.rooms, FlagKeys.showdown]) {
      SharedPreferences.setMockInitialValues({
        'app_mode': 'party',
        'flags_cache': _flags({off: false}),
      });
      final c = await _container();
      expect(c.read(partyAvailableProvider), isTrue, reason: '$off off');
      expect(c.read(effectiveAppModeProvider), AppMode.party, reason: '$off off');
    }
  });

  test('the hosted-party flag alone does not remove the party side', () async {
    SharedPreferences.setMockInitialValues({
      'flags_cache': _flags({FlagKeys.party: false}),
    });
    final c = await _container();
    expect(c.read(partyAvailableProvider), isTrue);
    expect(c.read(appModeChoiceNeededProvider), isTrue);
  });

  test('choosing the same side again tells nobody', () async {
    SharedPreferences.setMockInitialValues({'app_mode': 'party'});
    final c = await _container();
    var changes = 0;
    c.listen(appModeControllerProvider, (_, _) => changes++);
    await c.read(appModeControllerProvider.notifier).set(AppMode.party);
    expect(changes, 0);
    await c.read(appModeControllerProvider.notifier).set(AppMode.solo);
    expect(changes, 1);
  });

  test('forgetting the choice brings the doors back', () async {
    SharedPreferences.setMockInitialValues({'app_mode': 'solo'});
    final c = await _container();
    await c.read(appModeControllerProvider.notifier).clear();
    expect(c.read(appModeControllerProvider), isNull);
    expect(c.read(appModeChoiceNeededProvider), isTrue);
    expect((await SharedPreferences.getInstance()).getString('app_mode'), isNull);
  });
}
