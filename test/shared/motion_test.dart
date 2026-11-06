import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/shared/motion/motion.dart';

Widget _host({required MotionScale scale, required Widget child, TextDirection? dir}) =>
    MaterialApp(
      theme: buildLammaTheme(Brightness.light),
      home: MotionScope(
        scale: scale,
        child: Directionality(
          textDirection: dir ?? TextDirection.ltr,
          child: Center(child: SizedBox(width: 200, height: 100, child: child)),
        ),
      ),
    );

/// Sign of the turn: the perspective transform's (0, 2) entry is sin(angle).
double _turnSign(WidgetTester tester) {
  final turn = tester
      .widgetList<Transform>(find.byType(Transform))
      .firstWhere((t) => t.transform.entry(3, 2) != 0);
  return turn.transform.entry(0, 2).sign;
}

void main() {
  group('FlipCard', () {
    testWidgets('turns one way in LTR and the other in RTL, then only the back takes taps', (
      tester,
    ) async {
      for (final (dir, expected) in [(TextDirection.ltr, 1.0), (TextDirection.rtl, -1.0)]) {
        var flipped = false;
        var backTapped = false;
        late StateSetter set;
        await tester.pumpWidget(
          _host(
            scale: MotionScale.full,
            dir: dir,
            child: StatefulBuilder(
              builder: (context, setState) {
                set = setState;
                return FlipCard(
                  key: ValueKey(dir),
                  flipped: flipped,
                  front: const Text('front'),
                  back: TextButton(onPressed: () => backTapped = true, child: const Text('back')),
                );
              },
            ),
          ),
        );
        expect(find.text('front'), findsOneWidget);
        expect(find.text('back'), findsNothing);
        set(() => flipped = true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        expect(_turnSign(tester), expected, reason: '$dir');
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('front'), findsNothing);
        expect(find.text('back'), findsOneWidget);
        await tester.tap(find.text('back'));
        expect(backTapped, isTrue);
      }
    });

    testWidgets('reports where it landed and swaps at once under off motion', (tester) async {
      final landed = <bool>[];
      var flipped = false;
      late StateSetter set;
      await tester.pumpWidget(
        _host(
          scale: MotionScale.off,
          child: StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return FlipCard(
                flipped: flipped,
                onFlipped: landed.add,
                front: const Text('front'),
                back: const Text('back'),
              );
            },
          ),
        ),
      );
      set(() => flipped = true);
      await tester.pump();
      expect(find.text('back'), findsOneWidget);
      expect(find.text('front'), findsNothing);
      set(() => flipped = false);
      await tester.pump();
      expect(find.text('front'), findsOneWidget);
      expect(landed, [true, false]);
    });
  });

  group('FlipSwitcher', () {
    testWidgets('shows the old child through the first half, then the new one', (tester) async {
      var key = 'A';
      late StateSetter set;
      await tester.pumpWidget(
        _host(
          scale: MotionScale.full,
          child: StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return FlipSwitcher(child: Text(key, key: ValueKey(key)));
            },
          ),
        ),
      );
      set(() => key = 'B');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('A'), findsOneWidget);
      expect(find.text('B'), findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('B'), findsOneWidget);
      expect(find.text('A'), findsNothing);
    });

    for (final scale in [MotionScale.full, MotionScale.reduced]) {
      testWidgets('keeps the live child mounted as a turn starts and ends (${scale.name})', (
        tester,
      ) async {
        var key = 'A';
        late StateSetter set;
        await tester.pumpWidget(
          _host(
            scale: scale,
            child: StatefulBuilder(
              builder: (context, setState) {
                set = setState;
                return FlipSwitcher(child: _Probe(key, key: ValueKey(key)));
              },
            ),
          ),
        );
        final a = tester.state(find.byType(_Probe));
        set(() => key = 'B');
        await tester.pump();
        expect(tester.state(find.byType(_Probe).first), same(a), reason: 'outgoing remounted');
        await tester.pump(const Duration(milliseconds: 100));
        final b = tester.state(find.byKey(const ValueKey('B'), skipOffstage: false));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.state(find.byType(_Probe)), same(b), reason: 'incoming remounted at the end');
      });
    }

    testWidgets('swaps at once under off motion', (tester) async {
      var key = 'A';
      late StateSetter set;
      await tester.pumpWidget(
        _host(
          scale: MotionScale.off,
          child: StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return FlipSwitcher(child: Text(key, key: ValueKey(key)));
            },
          ),
        ),
      );
      set(() => key = 'B');
      await tester.pump();
      expect(find.text('B'), findsOneWidget);
      expect(find.text('A'), findsNothing);
    });
  });
}

class _Probe extends StatefulWidget {
  const _Probe(this.label, {super.key});

  final String label;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  Widget build(BuildContext context) => Text(widget.label);
}
