import 'package:flutter/widgets.dart';

import '../../../../shared/motion/motion.dart';

/// How far [controller] has scrolled from page [index]: 0 when that page is settled, -1 when
/// the page is one swipe ahead, 1 when it was left behind. 0 until the view has a size.
double pageDelta(PageController controller, int index) {
  if (!controller.hasClients) return 0;
  final page = controller.page;
  return page == null ? 0 : page - index;
}

/// Slides [child] sideways as its page in a [PageView] moves: with [depth] 0 it rides with the
/// page, a larger depth makes it trail on the way in and lead on the way out, so the layers of
/// one page arrive at different speeds. Holds still without decorative motion.
class PageParallax extends StatelessWidget {
  const PageParallax({
    required this.controller,
    required this.index,
    required this.depth,
    required this.child,
    super.key,
  });

  final PageController controller;
  final int index;
  final double depth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!context.motion.decor || depth == 0) return child;
    // A horizontal PageView runs right to left under RTL, so the page itself moves the other way.
    final sign = Directionality.of(context) == TextDirection.rtl ? 1.0 : -1.0;
    final width = MediaQuery.sizeOf(context).width;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final delta = pageDelta(controller, index);
        if (delta == 0) return child!;
        return Transform.translate(offset: Offset(sign * delta * width * depth, 0), child: child);
      },
      child: child,
    );
  }
}
