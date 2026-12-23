import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/home/presentation/widgets/home_entrance.dart';
import 'package:lamma/shared/motion/motion.dart';

import '../../helpers/pump_screen.dart';

/// A side of Home in small: the sections are built when [deal] is called, with the entrance
/// running or (for a section that comes late) over.
class _Host extends StatefulWidget {
  const _Host({required this.from, super.key, this.edgeToEdge = false});

  final HomeEntranceFrom from;
  final bool edgeToEdge;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with SingleTickerProviderStateMixin {
  late final AnimationController _window = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );
  bool _shown = false;

  void deal({required bool running}) => setState(() {
    _shown = true;
    if (running) _window.forward(from: 0);
  });

  @override
  void dispose() {
    _window.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HomeEntrance(
    from: widget.from,
    window: _window,
    child: Column(
      children: [
        if (_shown) ...[
          HomeEntry(
            index: 0,
            edgeToEdge: widget.edgeToEdge,
            child: const SizedBox(height: 100, width: 300, child: Text('first')),
          ),
          const HomeEntry(
            index: 1,
            child: SizedBox(height: 100, width: 300, child: Text('second')),
          ),
        ],
      ],
    ),
  );
}

void main() {
  /// Builds the sections and stops a moment into their entrance.
  Future<void> pump(
    WidgetTester tester, {
    required MotionScale motion,
    HomeEntranceFrom from = HomeEntranceFrom.below,
    bool running = true,
    bool edgeToEdge = false,
    Locale locale = en,
  }) async {
    final host = GlobalKey<_HostState>();
    await pumpScreen(
      tester,
      _Host(key: host, from: from, edgeToEdge: edgeToEdge),
      motion: motion,
      locale: locale,
    );
    host.currentState!.deal(running: running);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
  }

  double dx(WidgetTester tester, String text) => tester.getTopLeft(find.text(text)).dx;
  double dy(WidgetTester tester, String text) => tester.getTopLeft(find.text(text)).dy;

  Future<(double, double)> restAt(WidgetTester tester, String text) async {
    await settle(tester);
    return (dx(tester, text), dy(tester, text));
  }

  testWidgets('when Home opens the sections rise, one after another', (tester) async {
    await pump(tester, motion: MotionScale.full);
    final firstNow = dy(tester, 'first');
    final (_, firstRest) = await restAt(tester, 'first');
    expect(firstNow, greaterThan(firstRest));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('after a flip they come from the side the switch moved to', (tester) async {
    // Party is the end side: the right in English, the left in Arabic.
    await pump(tester, motion: MotionScale.full, from: HomeEntranceFrom.end);
    final ltrNow = dx(tester, 'first');
    final (ltrRest, _) = await restAt(tester, 'first');
    expect(ltrNow, greaterThan(ltrRest));

    await pump(tester, motion: MotionScale.full, from: HomeEntranceFrom.end, locale: arEG);
    final rtlNow = dx(tester, 'first');
    final (rtlRest, _) = await restAt(tester, 'first');
    expect(rtlNow, lessThan(rtlRest));
  });

  testWidgets('a band from edge to edge fades where it stands', (tester) async {
    await pump(tester, motion: MotionScale.full, from: HomeEntranceFrom.end, edgeToEdge: true);
    final now = dx(tester, 'first');
    final moving = dx(tester, 'second');
    final (rest, _) = await restAt(tester, 'first');
    expect(now, rest);
    expect(moving, isNot(dx(tester, 'second')));
  });

  testWidgets('a section built after the entrance just appears', (tester) async {
    await pump(tester, motion: MotionScale.full, running: false);
    expect(find.byType(Animate), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('reduced motion fades without moving; motion off plays nothing', (tester) async {
    await pump(tester, motion: MotionScale.reduced, from: HomeEntranceFrom.end);
    final now = (dx(tester, 'first'), dy(tester, 'first'));
    expect(find.byType(Animate), findsWidgets);
    expect(await restAt(tester, 'first'), now);

    await pump(tester, motion: MotionScale.off, from: HomeEntranceFrom.end);
    expect(find.byType(Animate), findsNothing);
  });
}
