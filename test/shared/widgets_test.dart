import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/theme/lamma_icons.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../helpers/pump_screen.dart';

void main() {
  group('LammaButton', () {
    testWidgets('a compact button sits in a Row and hugs its label', (tester) async {
      await pumpScreen(
        tester,
        Row(
          children: [
            const Expanded(child: TextField()),
            LammaButton(label: 'Join', expand: false, onPressed: () {}),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
      final button = tester.getSize(find.byType(LammaButton));
      expect(button.width, lessThan(200));
    });

    testWidgets('a full button fills its slot', (tester) async {
      await pumpScreen(
        tester,
        Column(
          children: [LammaButton(label: 'Go', onPressed: () {})],
        ),
      );
      expect(tester.getSize(find.byType(LammaButton)).width, 390);
    });

    testWidgets('a release never throws while the lip springs back', (tester) async {
      await pumpScreen(
        tester,
        Center(
          child: LammaButton(label: 'Go', expand: false, onPressed: () {}),
        ),
        motion: MotionScale.full,
      );
      final gesture = await tester.press(find.byType(LammaButton));
      // A ticker's first frame is its start; the second one carries the elapsed time.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.up();
      for (var i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('rows', () {
    testWidgets('an empty group renders nothing', (tester) async {
      await pumpScreen(tester, const RowGroup(title: 'Hidden', children: []));
      expect(find.text('Hidden'), findsNothing);
      expect(find.byType(GlowCard), findsNothing);
    });

    testWidgets('tapping anywhere on a switch row flips it', (tester) async {
      bool? got;
      await pumpScreen(
        tester,
        RowGroup(
          children: [
            LammaSwitchRow(
              icon: LammaIcons.volume,
              title: 'Sound',
              value: false,
              onChanged: (v) => got = v,
            ),
          ],
        ),
      );
      await tester.tap(find.text('Sound'));
      expect(got, isTrue);
    });

    testWidgets('a row with a destination shows a chevron and a badge', (tester) async {
      await pumpScreen(
        tester,
        LammaListRow(icon: LammaIcons.users, title: 'Friends', badge: 3, onTap: () {}),
      );
      expect(find.byIcon(LammaIcons.chevronEnd), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });
  });

  group('section header', () {
    testWidgets('See all appears only with a destination', (tester) async {
      var opened = false;
      await pumpScreen(
        tester,
        Column(
          children: [
            const SectionHeader(title: 'Plain'),
            SectionHeader(title: 'Linked', onSeeAll: () => opened = true),
          ],
        ),
      );
      expect(find.text('See all'), findsOneWidget);
      await tester.tap(find.text('See all'));
      expect(opened, isTrue);
    });
  });

  group('filter chips', () {
    testWidgets('"All" clears, a second tap on a chip clears too', (tester) async {
      String? selected = 'b';
      await pumpScreen(
        tester,
        StatefulBuilder(
          builder: (context, setState) => FilterChipRail<String>(
            items: const ['a', 'b'],
            selected: selected,
            allLabel: 'All',
            label: (s) => s.toUpperCase(),
            onSelected: (s) => setState(() => selected = s),
          ),
        ),
      );
      await tester.tap(find.text('B'));
      await tester.pump();
      expect(selected, isNull);
      await tester.tap(find.text('A'));
      await tester.pump();
      expect(selected, 'a');
      await tester.tap(find.text('All'));
      await tester.pump();
      expect(selected, isNull);
    });
  });

  group('sign-in banner', () {
    testWidgets('members never see it', (tester) async {
      await pumpScreen(tester, const SignInBanner());
      expect(find.text('Sign in'), findsNothing);
    });

    testWidgets('guests go to the sign-in screens, flagged as an upgrade', (tester) async {
      final nav = await pumpScreen(tester, const SignInBanner(), auth: guestAuth());
      await tester.tap(find.text('Sign in'));
      await settle(tester);
      expect(nav, ['/auth?upgrade=1']);
    });
  });

  group('app bar', () {
    testWidgets('back from a screen opened cold by a link goes Home', (tester) async {
      final nav = await pumpScreen(
        tester,
        const Scaffold(
          appBar: LammaAppBar(title: 'Friends'),
          body: SizedBox(),
        ),
      );
      await tester.tap(find.byType(BackButton));
      await settle(tester);
      expect(nav, ['/home']);
    });

    testWidgets('the shared back button does the same inside a sliver app bar', (tester) async {
      final nav = await pumpScreen(
        tester,
        const Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                automaticallyImplyLeading: false,
                leading: LammaBackButton(),
                title: Text('Quiz'),
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.byType(BackButton));
      await settle(tester);
      expect(nav, ['/home']);
    });
  });

  group('empty state', () {
    testWidgets('offers a button only when there is something to do', (tester) async {
      await pumpScreen(
        tester,
        Column(
          children: [
            const EmptyState(title: 'Nothing yet'),
            EmptyState(title: 'No friends', actionLabel: 'Invite', onAction: () {}),
          ],
        ),
      );
      expect(find.byType(LammaButton), findsOneWidget);
      expect(find.text('Invite'), findsOneWidget);
    });
  });
}
