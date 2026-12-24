import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/mode.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fixtures.dart';

void main() {
  // The mode's words follow the device's language.
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the modes come in the order players look for them', () {
    const mine = Mode(id: 'x', slug: 'classic', name: 'My rules');
    final order = inModeOrder([
      mine,
      officialMode('buzzer'),
      officialMode('classic'),
      officialMode('teams'),
      officialMode('speed-run'),
      officialMode('party'),
    ]);
    expect(
      [for (final m in order) m.name],
      [
        'party',
        'speed-run',
        'classic',
        'teams',
        'buzzer',
        // A mode somebody made goes after the app's own, whatever it is called.
        'My rules',
      ],
    );
  });

  group('Teams in a room', () {
    final teams = officialMode('teams', formats: ['CLASSIC']);

    Future<List<String>> modesOf({
      bool on = true,
      String format = 'CLASSIC',
      bool known = true,
      List<Mode>? listed,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await Prefs.load();
      final container = ProviderContainer(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          flagProvider(FlagKeys.teamPlay).overrideWithValue(on),
          modesRepositoryProvider.overrideWithValue(FakeModes([if (known) teams])),
          modesProvider(format: format).overrideWith(
            (ref) async => listed ?? [officialMode('classic'), officialMode('speed-run')],
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(roomModesProvider(format: format), (_, _) {});
      return [
        for (final m in await container.read(roomModesProvider(format: format).future)) m.name,
      ];
    }

    test('joins the list while the server has it on', () async {
      expect(await modesOf(), ['speed-run', 'classic', 'teams']);
      expect(await modesOf(on: false), ['speed-run', 'classic']);
    });

    test('is offered only for a format it plays, and only once', () async {
      expect(await modesOf(format: 'GRID'), ['speed-run', 'classic']);
      expect(await modesOf(listed: [officialMode('classic'), teams]), ['classic', 'teams']);
    });

    test('a server that does not know it leaves the other modes there', () async {
      expect(await modesOf(known: false), ['speed-run', 'classic']);
    });
  });
}
