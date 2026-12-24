import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/party_packs/presentation/my_packs_screen.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/studio/data/studio_repository.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';

class _Studio extends Mock implements StudioRepository;

void main() {
  QuizCard pack(String status) => QuizCard(
    id: 'p1',
    title: 'My cousins',
    format: QuizFormat.classic,
    itemCount: 10,
    status: status,
    publishedVersion: status == 'DRAFT' ? null : 1,
  );

  Future<NavLog> menu(WidgetTester tester, QuizCard card) async {
    final nav = await pumpScreen(
      tester,
      PackRow(card: card),
      overrides: [studioRepositoryProvider.overrideWithValue(_Studio())],
    );
    await tester.tap(find.byIcon(LammaIcons.more));
    await settle(tester);
    return nav;
  }

  testWidgets('a pack of my own can be played alone from its menu', (tester) async {
    final nav = await menu(tester, pack('PRIVATE'));
    await tester.tap(find.text('Play solo'));
    await settle(tester);
    expect(nav.single, startsWith('/quiz/p1/play'));
  });

  testWidgets('a draft has nothing to play yet', (tester) async {
    await menu(tester, pack('DRAFT'));
    expect(find.text('Play solo'), findsNothing);
  });
}
