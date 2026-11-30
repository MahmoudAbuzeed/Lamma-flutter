import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/theme/lamma_icons.dart';
import 'package:lamma/core/theme/lamma_panes.dart';
import 'package:lamma/features/play/hud/play_hud.dart';
import 'package:lamma/features/play/inputs/discrete_inputs.dart';
import 'package:lamma/features/play/presentation/mode_intro_card.dart';
import 'package:lamma/features/play/prompts/prompt_view.dart';
import 'package:lamma/features/play/renderers/common.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/quiz/presentation/mode_style.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';

int _art(WidgetTester tester, String emoji) =>
    tester.widgetList<LammaEmoji>(find.byType(LammaEmoji)).where((e) => e.emoji == emoji).length;

void main() {
  for (final locale in [en, arEG]) {
    testWidgets('true/false: marks are icons, the buttons carry plain labels '
        '(${locale.languageCode})', (tester) async {
      bool? picked;
      await pumpScreen(
        tester,
        Padding(
          padding: const EdgeInsets.all(16),
          child: TrueFalseInput(picked: null, pickState: PickState.none, onPick: (v) => picked = v),
        ),
        locale: locale,
      );
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);
      // The swipe hint and the two buttons.
      expect(find.byIcon(LammaIcons.checkCircle), findsNWidgets(2));
      expect(find.byIcon(LammaIcons.cancelCircle), findsNWidgets(2));
      expect(_art(tester, '👈'), 1);
      expect(_art(tester, '👉'), 1);
      await tester.tap(
        find.ancestor(of: find.byIcon(LammaIcons.checkCircle).last, matching: find.byType(Squishy)),
      );
      expect(picked, isTrue);
    });
  }

  testWidgets('true/false in Arabic: false on the left, true on the right, '
      'and a swipe to the right is true', (tester) async {
    bool? picked;
    await pumpScreen(
      tester,
      Padding(
        padding: const EdgeInsets.all(16),
        child: TrueFalseInput(picked: null, pickState: PickState.none, onPick: (v) => picked = v),
      ),
      locale: arEG,
    );
    final falseButton = tester.getCenter(find.text('غلط'));
    final trueButton = tester.getCenter(find.text('صح'));
    expect(falseButton.dx, lessThan(trueButton.dx));
    final hintFalse = tester.getCenter(find.byIcon(LammaIcons.cancelCircle).first);
    final hintTrue = tester.getCenter(find.byIcon(LammaIcons.checkCircle).first);
    expect(hintFalse.dx, lessThan(hintTrue.dx));
    final left = tester.widgetList<LammaEmoji>(find.byType(LammaEmoji)).first;
    expect(left.emoji, '👈');
    await tester.drag(find.byIcon(LammaIcons.checkCircle).first, const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(picked, isTrue);
  });

  testWidgets('true/false: an answered card shows the pick alone', (tester) async {
    await pumpScreen(
      tester,
      Padding(
        padding: const EdgeInsets.all(16),
        child: TrueFalseInput(picked: false, pickState: PickState.wrong, onPick: (_) {}),
      ),
    );
    expect(find.byIcon(LammaIcons.cancelCircle), findsNWidgets(2));
    expect(find.byIcon(LammaIcons.checkCircle), findsOneWidget);
    expect(_art(tester, '👈'), 0);
  });

  testWidgets('the wager picker draws its coins as art and locks with an icon', (tester) async {
    int? bet;
    await pumpScreen(
      tester,
      Padding(
        padding: const EdgeInsets.all(16),
        child: WagerPicker(min: 100, max: 1000, score: 500, onConfirm: (v) => bet = v),
      ),
    );
    expect(tester.takeException(), isNull);
    expectNoEmojiText(tester);
    expect(_art(tester, '🎰'), 1);
    expect(_art(tester, '🪙'), 1);
    await tester.tap(find.byIcon(LammaIcons.lock));
    expect(bet, 100);
  });

  testWidgets('HUD pieces and inputs draw art, never emoji text', (tester) async {
    await pumpScreen(
      tester,
      ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Row(
            children: [
              StreakFlame(streak: 0),
              StreakFlame(streak: 5),
              LivesHearts(lives: 2, max: 3),
            ],
          ),
          HintPill(hint: 'Starts with C', revealed: true, onReveal: () {}),
          HintPill(hint: 'Starts with C', revealed: false, onReveal: () {}),
          SliderInput(
            range: const SliderRange(min: 0, max: 10),
            answered: true,
            revealValue: 7,
            onSubmit: (_) {},
          ),
          SliderInput(range: const SliderRange(min: 0, max: 10), answered: false, onSubmit: (_) {}),
          EmojiInput(
            options: const ['🔥', '🦁'],
            picked: null,
            pickState: PickState.none,
            onPick: (_) {},
          ),
          const InputComingSoon(label: '📍'),
          const PromptBanner(
            item: QuizItem(
              id: 'i1',
              prompt: ItemPrompt(kind: PromptKind.text, text: 'Egypt'),
              input: ItemInput(kind: InputKind.tapRegion),
            ),
            index: 0,
            total: 3,
          ),
          const PromptView(
            prompt: ItemPrompt(kind: PromptKind.emoji, text: '🔥👑'),
          ),
          const SizedBox(height: 120, child: ZoomableImage(url: null, height: 120)),
        ],
      ),
    );
    expect(tester.takeException(), isNull);
    expectNoEmojiText(tester);
    expect(_art(tester, '❤️'), 3);
    expect(_art(tester, '💡'), 2);
    expect(_art(tester, '🎯'), 1);
    expect(_art(tester, '👆'), 1);
    expect(_art(tester, '🖼️'), 1);
    expect(find.text('Confirm'), findsOneWidget);
    expect(find.byIcon(LammaIcons.check), findsOneWidget);
  });

  for (final locale in [en, arEG]) {
    testWidgets('the intro is one pane in the quiz colour, with the level and rules on it '
        '(${locale.languageCode})', (tester) async {
      await pumpScreen(
        tester,
        ModeIntroCard(
          card: const QuizCard(
            id: 'q',
            title: 'Guess the film',
            lang: 'en',
            format: QuizFormat.classic,
            category: TaxonomyRef(
              id: 'c',
              slug: 'entertainment',
              nameEn: 'Entertainment',
              nameAr: 'ترفيه',
              icon: '🎬',
            ),
          ),
          mode: officialMode('minefield'),
          difficulty: DifficultyLevel.hard,
          countdown: 2,
        ),
        locale: locale,
      );
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);
      // The pane itself and the cover set into it.
      expect(find.byType(GlassPane), findsNWidgets(2));
      expect(tester.widget<GlassPane>(find.byType(GlassPane).first).hue, PaneHue.amber);
      expect(find.text('Guess the film'), findsOneWidget);
      expect(find.text('minefield'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      // The emblem, and the lives rule chip.
      expect(_art(tester, '💣'), 2);
      expect(find.byType(DifficultyBadge), findsNothing);
    });
  }

  testWidgets("the intro names the clock as it will run, in the reader's words", (tester) async {
    await pumpScreen(
      tester,
      ModeIntroCard(
        card: const QuizCard(
          id: 'q',
          title: 'Flags',
          lang: 'ar',
          format: QuizFormat.multipleChoice,
        ),
        mode: officialMode('classic'),
        clockSeconds: 120,
        countdown: 2,
      ),
      locale: arEG,
    );
    expect(tester.takeException(), isNull);
    final chips = tester.widgetList<RuleChip>(find.byType(RuleChip)).map((c) => c.text).toList();
    expect(chips.first, contains('دقيقتين'));
    expect(chips.join(' '), isNot(contains('300')));
  });

  testWidgets('result stars fill from the reading start: from the right in Arabic', (tester) async {
    await pumpScreen(tester, const Center(child: StarRating(stars: 1)), locale: arEG);
    await tester.pumpAndSettle();
    final filled = tester.getCenter(find.byIcon(LammaIcons.starFilled)).dx;
    for (final empty in tester.widgetList<Icon>(find.byIcon(LammaIcons.star))) {
      expect(filled, greaterThan(tester.getCenter(find.byWidget(empty)).dx));
    }
  });
}
