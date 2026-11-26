import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/shared/widgets/quiz_card_tile.dart';

import '../helpers/pump_screen.dart';

void main() {
  testWidgets('a card with a cover shows it through the cover link, cached by its id', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      const SizedBox(
        width: 200,
        height: 120,
        child: QuizCover(
          card: QuizCard(id: 'q1', title: 'Flags', coverMediaId: 'cat-flags-ab12'),
        ),
      ),
    );
    final image = tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
    expect(image.imageUrl, endsWith('/api/media/cat-flags-ab12/cover'));
    expect(image.cacheKey, 'cover:cat-flags-ab12');
  });

  testWidgets('a card without one keeps its category art', (tester) async {
    await pumpScreen(
      tester,
      const SizedBox(
        width: 200,
        height: 120,
        child: QuizCover(
          card: QuizCard(id: 'q1', title: 'x'),
        ),
      ),
    );
    expect(find.byType(CachedNetworkImage), findsNothing);
  });
}
