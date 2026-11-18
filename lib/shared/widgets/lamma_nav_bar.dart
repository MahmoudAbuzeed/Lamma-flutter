import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';

/// One destination of [LammaNavBar].
class LammaNavItem {
  const LammaNavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.badge = 0,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;

  /// Count pinned to the icon's corner; 0 hides it, past 9 it reads "9+".
  final int badge;
}

/// Start and width of a tab slot as fractions of the row.
typedef _Span = ({double start, double width});

/// The floating dock under the tabs: a glass pill above the home indicator.
/// The selected tab opens into a brand chip carrying its label; a tap glides
/// the chip to the new tab, stretching a touch on the way, and the icon lands
/// with a wiggle. Other tabs keep only their icon, which is how five Arabic
/// labels fit a phone. Slot order and the glide follow the text direction.
///
/// Goes in `Scaffold.bottomNavigationBar` with `extendBody: true`, so content
/// scrolls under the glass; a tab's scroll view then reads the bar's height
/// from `MediaQuery.padding.bottom`.
class LammaNavBar extends StatefulWidget {
  const LammaNavBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    super.key,
  });

  final List<LammaNavItem> items;
  final int selectedIndex;

  /// Also fires for the selected tab, which bounces to acknowledge the tap.
  final ValueChanged<int> onSelect;

  static const double pillHeight = 60;

  /// The sliding chip, for tests.
  static const Key chipKey = Key('lamma-nav-chip');

  @override
  State<LammaNavBar> createState() => _LammaNavBarState();
}

class _LammaNavBarState extends State<LammaNavBar> with TickerProviderStateMixin {
  /// The open slot is this many icon-only slots wide.
  static const double _chipWeight = 2.6;
  static const double _inset = 6;
  static const double _chipRadius = 18;
  static const double _blur = 18;
  static const double _stretch = 14;

  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: Motion.enter,
    value: 1,
  );
  late final AnimationController _enter = AnimationController(vsync: this, duration: Motion.enter);
  late final CurvedAnimation _entered = CurvedAnimation(parent: _enter, curve: Motion.emphasized);
  late final Animation<Offset> _rise = Tween(
    begin: const Offset(0, 0.6),
    end: Offset.zero,
  ).animate(_entered);

  late List<double> _fromWeights;
  late List<double> _toWeights;
  late _Span _chipFrom;
  late _Span _chipTo;

  /// The tab the chip is heading to; its icon does the landing bounce.
  int _landing = 0;
  MotionScale _scale = MotionScale.full;

  @override
  void initState() {
    super.initState();
    _snap(widget.selectedIndex);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scale = context.motion;
    if (_enter.value == 0 && !_enter.isAnimating) {
      if (_scale.structure) {
        _enter.forward();
      } else {
        _enter.value = 1;
      }
    }
  }

  @override
  void didUpdateWidget(LammaNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      // A flag toggled a tab: there is no slot to glide from.
      _snap(widget.selectedIndex);
    } else if (oldWidget.selectedIndex != widget.selectedIndex) {
      _glideTo(widget.selectedIndex);
    }
  }

  @override
  void dispose() {
    _entered.dispose();
    _enter.dispose();
    _glide.dispose();
    super.dispose();
  }

  List<double> _weightsFor(int selected) => [
    for (var i = 0; i < widget.items.length; i++) i == selected ? _chipWeight : 1.0,
  ];

  static List<_Span> _spansOf(List<double> weights) {
    final total = weights.fold<double>(0, (sum, w) => sum + w);
    final spans = <_Span>[];
    var start = 0.0;
    for (final w in weights) {
      spans.add((start: start, width: w / total));
      start += w / total;
    }
    return spans;
  }

  double get _eased => Motion.emphasized.transform(_glide.value);

  List<double> _weightsNow() {
    final t = _eased;
    return [
      for (var i = 0; i < _toWeights.length; i++) lerpDouble(_fromWeights[i], _toWeights[i], t)!,
    ];
  }

  _Span _chipNow() {
    final t = _eased;
    return (
      start: lerpDouble(_chipFrom.start, _chipTo.start, t)!,
      width: lerpDouble(_chipFrom.width, _chipTo.width, t)!,
    );
  }

  void _snap(int index) {
    _landing = index;
    _fromWeights = _toWeights = _weightsFor(index);
    _chipFrom = _chipTo = _spansOf(_toWeights)[index];
    _glide.value = 1;
  }

  /// Starts from wherever the chip is now, so a tap mid-glide never jumps.
  void _glideTo(int index) {
    _fromWeights = _weightsNow();
    _chipFrom = _chipNow();
    _toWeights = _weightsFor(index);
    _chipTo = _spansOf(_toWeights)[index];
    _landing = index;
    if (_scale.structure) {
      _glide.forward(from: 0);
    } else {
      _glide.value = 1;
    }
  }

  void _tap(int index) {
    if (index == widget.selectedIndex) _glideTo(index);
    widget.onSelect(index);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final decor = _scale.decor;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final shape = LammaShape.squircle(LammaRadius.xl);
    Widget pill = DecoratedBox(
      decoration: ShapeDecoration(
        color: decor ? c.surface.withValues(alpha: 0.86) : c.surface,
        shape: LammaShape.squircle(LammaRadius.xl, side: BorderSide(color: c.outline)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(_inset),
        child: LayoutBuilder(builder: (context, box) => _row(context, box.maxWidth)),
      ),
    );
    if (decor) {
      pill = ClipPath(
        clipper: ShapeBorderClipper(shape: shape),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: _blur, sigmaY: _blur),
          child: pill,
        ),
      );
    }
    return RepaintBoundary(
      child: FadeTransition(
        opacity: _entered,
        child: SlideTransition(
          position: _rise,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              LammaSpace.gutter,
              LammaSpace.sm,
              LammaSpace.gutter,
              math.max(LammaSpace.md, safeBottom - LammaSpace.sm),
            ),
            child: SizedBox(
              height: LammaNavBar.pillHeight,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: shape,
                  shadows: decor ? LammaGlow.card(context) : LammaGlow.none(),
                ),
                child: pill,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, double width) {
    final c = context.colors;
    final decor = _scale.decor;
    final chipShape = LammaShape.squircle(_chipRadius);
    final chipShadows = decor
        ? [
            BoxShadow(
              color: c.saffron.withValues(alpha: 0.35),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ]
        : const <BoxShadow>[];
    return AnimatedBuilder(
      animation: _glide,
      builder: (context, _) {
        final t = _glide.value;
        final weights = _weightsNow();
        final spans = _spansOf(weights);
        final chip = _chipNow();
        // Mid-glide the chip widens a touch, like a drop sliding on glass.
        final stretch = decor ? _stretch * math.sin(math.pi * t) : 0.0;
        final pop = decor ? Motion.overshoot.transform(t) : 1.0;
        return Stack(
          children: [
            PositionedDirectional(
              start: chip.start * width - stretch / 2,
              width: chip.width * width + stretch,
              top: 0,
              bottom: 0,
              child: DecoratedBox(
                key: LammaNavBar.chipKey,
                decoration: ShapeDecoration(
                  color: c.saffron,
                  shape: chipShape,
                  shadows: chipShadows,
                ),
              ),
            ),
            for (var i = 0; i < widget.items.length; i++)
              PositionedDirectional(
                start: spans[i].start * width,
                width: spans[i].width * width,
                top: 0,
                bottom: 0,
                child: _Slot(
                  item: widget.items[i],
                  selected: i == widget.selectedIndex,
                  open: ((weights[i] - 1) / (_chipWeight - 1)).clamp(0.0, 1.0),
                  pop: i == _landing ? pop : 1,
                  onTap: () => _tap(i),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({
    required this.item,
    required this.selected,
    required this.open,
    required this.pop,
    required this.onTap,
  });

  final LammaNavItem item;
  final bool selected;

  /// 0 is icon only, 1 the full chip with its label.
  final double open;

  /// Progress of the landing bounce; 1 at rest.
  final double pop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final tint = Color.lerp(c.textMuted, c.onSaffron, open)!;
    Widget icon = SizedBox(
      width: 28,
      height: 28,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Icon(item.icon, size: 24, color: tint.withValues(alpha: 1 - open)),
          Icon(item.activeIcon, size: 24, color: tint.withValues(alpha: open)),
          if (item.badge > 0)
            PositionedDirectional(top: -5, end: -7, child: _Badge(count: item.badge)),
        ],
      ),
    );
    // Always wrapped, so the subtree (and the badge's pop) survives the bounce.
    icon = Transform.rotate(
      angle: (1 - pop) * 0.35 * (rtl ? 1 : -1),
      child: Transform.scale(scale: 0.7 + 0.3 * pop, child: icon),
    );
    // The label only reads once the chip is nearly under it.
    final labelAlpha = open * open * open;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: Squishy(
        onTap: onTap,
        pressedScale: 0.9,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                icon,
                Flexible(
                  child: ClipRect(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: open,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(start: LammaSpace.sm),
                        child: Text(
                          item.label,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.clip,
                          style: LammaType.labelLg.copyWith(
                            color: c.onSaffron.withValues(alpha: labelAlpha),
                            fontWeight: FontWeight.w600,
                            fontVariations: const [FontVariation('wght', 600)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = count > 9 ? '9+' : '$count';
    return PopIn(
      key: ValueKey(text),
      child: Container(
        height: 18,
        constraints: const BoxConstraints(minWidth: 18),
        padding: const EdgeInsets.symmetric(horizontal: 5),
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: c.coral,
          shape: StadiumBorder(side: BorderSide(color: c.surface, width: 2)),
        ),
        child: Text(
          text,
          textDirection: TextDirection.ltr,
          style: LammaType.labelSm.copyWith(
            color: c.onCoral,
            height: 1,
            fontWeight: FontWeight.w700,
            fontVariations: const [FontVariation('wght', 700)],
          ),
        ),
      ),
    );
  }
}
