import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/quiz_style.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:lottie/lottie.dart';

import '../helpers/pump_screen.dart';

void main() {
  Future<void> preload(WidgetTester tester) => tester.runAsync(() async {
    for (final icon in PackIcon.values) {
      await AssetLottie(icon.asset, backgroundLoading: true).load();
    }
  });

  double progress(WidgetTester tester) =>
      tester.widget<LottieBuilder>(find.byType(LottieBuilder).first).controller!.value;

  testWidgets('every icon has its file, and draws', (tester) async {
    await preload(tester);
    await pumpScreen(
      tester,
      Wrap(children: [for (final icon in PackIcon.values) PackIconView(icon, color: Colors.teal)]),
    );
    expect(find.byType(RawLottie), findsNWidgets(PackIcon.values.length));
    expect(tester.takeException(), isNull);
  });

  testWidgets('plays to the whole drawing, rests, and plays again on a cover', (tester) async {
    await preload(tester);
    await pumpScreen(
      tester,
      const PackIconView(PackIcon.sports, color: Colors.teal, play: PackIconPlay.replay),
      motion: MotionScale.full,
    );
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
    expect(progress(tester), PackIcon.sports.rest);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 300));
    expect(progress(tester), lessThan(PackIcon.sports.rest));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('holds the whole drawing with reduced motion', (tester) async {
    await preload(tester);
    await pumpScreen(
      tester,
      const PackIconView(PackIcon.science, color: Colors.teal, play: PackIconPlay.replay),
      motion: MotionScale.reduced,
    );
    expect(progress(tester), PackIcon.science.rest);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('another pack in the same place plays its own icon', (tester) async {
    await preload(tester);
    final icon = ValueNotifier(PackIcon.food);
    addTearDown(icon.dispose);
    await pumpScreen(
      tester,
      ValueListenableBuilder(
        valueListenable: icon,
        builder: (_, value, _) => PackIconView(value, color: Colors.teal),
      ),
      motion: MotionScale.full,
    );
    icon.value = PackIcon.science;
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(progress(tester), PackIcon.science.rest);
  });

  test('a pack takes its own icon, then its category’s, then a general one', () {
    const movies = TaxonomyRef(id: 'c', slug: 'movies');
    QuizCard card(List<String> tags, [TaxonomyRef? category]) =>
        QuizCard(id: 'q', title: 't', tags: tags, category: category);
    expect(card(['catalog:nineties-kids'], movies).icon, PackIcon.retro);
    expect(card(['party', 'catalog:iconic-lines'], movies).icon, PackIcon.movies);
    expect(card(['catalog:topic-space']).icon, PackIcon.rocket);
    expect(card(const []).icon, PackIcon.knowledge);
    expect(PackIcon.ofCategory('added-later'), PackIcon.knowledge);
  });
}
