import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/home/presentation/widgets/mystery_card.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

class _Discover extends Mock implements DiscoverRepository;

void main() {
  testWidgets('face-down, draws on tap, shuffles, and plays the pick', (tester) async {
    final repo = _Discover();
    when(
      () => repo.random(
        lang: any(named: 'lang'),
        format: any(named: 'format'),
      ),
    ).thenAnswer((_) async => quiz('x', title: 'Egyptian films'));
    final nav = await pumpScreen(
      tester,
      const MysteryCard(),
      overrides: [discoverRepositoryProvider.overrideWithValue(repo)],
    );
    expect(find.text('Lucky card'), findsOneWidget);
    expect(find.text('Egyptian films'), findsNothing);
    await tester.tap(find.text('Lucky card'));
    await settle(tester);
    expect(find.text('Lucky pick'), findsOneWidget);
    expect(find.text('Egyptian films'), findsOneWidget);
    await tester.tap(find.byTooltip('Shuffle'));
    await settle(tester);
    verify(
      () => repo.random(
        lang: any(named: 'lang'),
        format: any(named: 'format'),
      ),
    ).called(2);
    expect(find.text('Egyptian films'), findsOneWidget);
    await tester.tap(find.text("Let's play!"));
    await settle(tester);
    expect(nav, contains('/quiz/x'));
  });

  testWidgets('face-down it fills its slot: the way in sits at the bottom and draws', (
    tester,
  ) async {
    final repo = _Discover();
    when(
      () => repo.random(
        lang: any(named: 'lang'),
        format: any(named: 'format'),
      ),
    ).thenAnswer((_) async => quiz('x', title: 'Egyptian films'));
    for (final scale in [1.0, 1.4]) {
      await pumpScreen(
        tester,
        MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: const Align(alignment: Alignment.topCenter, child: MysteryCard()),
        ),
        overrides: [discoverRepositoryProvider.overrideWithValue(repo)],
      );
      expect(tester.takeException(), isNull);
      final card = tester.getRect(find.byType(MysteryCard));
      final draw = tester.getRect(find.widgetWithText(LammaButton, 'Draw a card'));
      // Nothing is left empty under the name: the button reaches the pane's lower edge.
      expect(card.bottom - draw.bottom, lessThan(24), reason: 'at text scale $scale');
      expect(tester.getRect(find.text('Lucky card')).top - card.top, lessThan(24));
    }
    await tester.tap(find.widgetWithText(LammaButton, 'Draw a card'));
    await settle(tester);
    expect(find.text('Egyptian films'), findsOneWidget);
  });

  testWidgets('an empty draw says so and stays face-down', (tester) async {
    final repo = _Discover();
    when(
      () => repo.random(
        lang: any(named: 'lang'),
        format: any(named: 'format'),
      ),
    ).thenAnswer((_) async => null);
    await pumpScreen(
      tester,
      const MysteryCard(),
      overrides: [discoverRepositoryProvider.overrideWithValue(repo)],
    );
    await tester.tap(find.text('Lucky card'));
    await settle(tester);
    expect(find.text('No quiz right now, try again'), findsOneWidget);
    expect(find.text('Lucky card'), findsOneWidget);
  });

  testWidgets('a failed draw shows the error and stays face-down', (tester) async {
    final repo = _Discover();
    when(
      () => repo.random(
        lang: any(named: 'lang'),
        format: any(named: 'format'),
      ),
    ).thenThrow(Exception('boom'));
    await pumpScreen(
      tester,
      const MysteryCard(),
      overrides: [discoverRepositoryProvider.overrideWithValue(repo)],
    );
    await tester.tap(find.text('Lucky card'));
    await settle(tester);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Lucky card'), findsOneWidget);
  });
}
