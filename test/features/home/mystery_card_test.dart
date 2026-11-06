import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/home/presentation/widgets/mystery_card.dart';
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
