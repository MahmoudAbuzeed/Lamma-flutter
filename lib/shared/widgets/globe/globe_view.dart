import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../motion/motion.dart';
import 'globe_controller.dart';
import 'globe_data.dart';
import 'globe_painter.dart';
import 'globe_projection.dart';

const double _deg = math.pi / 180;

/// The interactive earth: drag rotates (with a fling), pinch zooms around the
/// fingers, a tap resolves to a tappable region (with a finger-sized halo) or
/// to a point, and a quick second tap on the same spot zooms in around it.
/// Pure UI: no engine, no socket, no Riverpod.
class GlobeView extends StatefulWidget {
  const GlobeView({
    required this.data,
    super.key,
    this.overlay,
    this.controller,
    this.marks = const GlobeMarks(),
    this.surface,
    this.onRegionTap,
    this.onPointTap,
    this.onMiss,
    this.showGraticule = true,
    this.zoomButtons = true,
    this.haloPx = 22,
    this.tapAnyRegion = false,
  });

  final GlobeData data;
  final GlobeData? overlay;
  final GlobeController? controller;
  final GlobeMarks marks;
  final GlobeSurface? surface;
  final ValueChanged<String>? onRegionTap;
  final void Function(double lat, double lng)? onPointTap;
  final VoidCallback? onMiss;
  final bool showGraticule;
  final bool zoomButtons;

  /// Taps this close (in pixels) to a tappable region still count for it.
  final double haloPx;

  /// A tap on land outside [GlobeMarks.tappable] still reports its region, so a
  /// quiz can score it as wrong; the halo then applies to taps on the sea only.
  final bool tapAnyRegion;

  @override
  State<GlobeView> createState() => _GlobeViewState();
}

class _GlobeViewState extends State<GlobeView>
    with TickerProviderStateMixin
    implements GlobeAnimator {
  /// A tap this soon after the last one, and this close to it, zooms instead
  /// of tapping. The first tap is never held back to wait for a second: a tap
  /// on a region answers at once.
  static const _secondTapWindow = Duration(milliseconds: 250);
  static const _secondTapSlop = 40.0;
  static const _secondTapZoom = 2.0;

  GlobeController? _own;
  Timer? _tapWindow;
  Offset? _lastTap;
  Size _size = Size.zero;
  late final AnimationController _fling = AnimationController.unbounded(vsync: this)
    ..addListener(_onFling);
  late final AnimationController _fly = AnimationController(vsync: this, duration: Motion.slow)
    ..addListener(_onFly);
  Offset _flingDir = Offset.zero;
  double _flingLast = 0;
  GlobeCamera? _flyFrom;
  GlobeCamera? _flyTo;
  double _startZoom = 1;
  ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;

  GlobeController get _ctrl => widget.controller ?? (_own ??= GlobeController());

  @override
  void initState() {
    super.initState();
    _ctrl.attach(this);
  }

  @override
  void didUpdateWidget(GlobeView old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      (old.controller ?? _own)?.detach(this);
      _ctrl.attach(this);
    }
  }

  @override
  void dispose() {
    _ctrl.detach(this);
    _tapWindow?.cancel();
    _fling.dispose();
    _fly.dispose();
    _shader?.dispose();
    _own?.dispose();
    super.dispose();
  }

  ui.FragmentShader? _shaderFor(GlobeSurface? s) {
    if (s == null) return null;
    if (_program != s.program) {
      _shader?.dispose();
      _program = s.program;
      _shader = s.program.fragmentShader();
    }
    return _shader;
  }

  // GlobeAnimator

  @override
  void flyTo(GlobeCamera target) {
    _fling.stop();
    final from = _ctrl.camera;
    final lng = from.lng + GlobeCamera.wrapLng(target.lng - from.lng);
    _flyFrom = from;
    _flyTo = target.copyWith(lng: lng);
    _fly.forward(from: 0);
  }

  @override
  void stop() {
    _fling.stop();
    _fly.stop();
  }

  @override
  bool get isFlying => _fly.isAnimating;

  void _onFly() {
    final a = _flyFrom;
    final b = _flyTo;
    if (a == null || b == null) return;
    final t = Motion.emphasized.transform(_fly.value);
    _ctrl.set(
      GlobeCamera(
        lat: a.lat + (b.lat - a.lat) * t,
        lng: a.lng + (b.lng - a.lng) * t,
        zoom: math.exp(math.log(a.zoom) + (math.log(b.zoom) - math.log(a.zoom)) * t),
      ),
    );
  }

  void _onFling() {
    final v = _fling.value;
    final step = v - _flingLast;
    _flingLast = v;
    if (step == 0 || _size.isEmpty) return;
    final d = _projection.dragDelta(_flingDir.dx * step, _flingDir.dy * step);
    _ctrl.rotateBy(dLat: d.dLat, dLng: d.dLng);
  }

  GlobeProjection get _projection => GlobeProjection(camera: _ctrl.camera, size: _size);

  // Gestures

  void _scaleStart(ScaleStartDetails d) {
    stop();
    _startZoom = _ctrl.camera.zoom;
  }

  void _scaleUpdate(ScaleUpdateDetails d) {
    if (_size.isEmpty) return;
    if (d.pointerCount > 1 && d.scale != 1) {
      _ctrl.zoomTo(_startZoom * d.scale, focal: d.localFocalPoint, viewport: _size);
    }
    final delta = d.focalPointDelta;
    if (delta != Offset.zero) {
      final dd = _projection.dragDelta(delta.dx, delta.dy);
      _ctrl.rotateBy(dLat: dd.dLat, dLng: dd.dLng);
    }
  }

  void _scaleEnd(ScaleEndDetails d) {
    final v = d.velocity.pixelsPerSecond;
    final speed = v.distance;
    if (speed < 60 || !context.motion.structure) return;
    _flingDir = v / speed;
    _flingLast = 0;
    _fling.animateWith(FrictionSimulation(0.135, 0, speed));
  }

  void _tapUp(TapUpDetails d) {
    if (_size.isEmpty) return;
    final at = d.localPosition;
    final last = _lastTap;
    final second = (_tapWindow?.isActive ?? false) && last != null;
    _tapWindow?.cancel();
    _lastTap = at;
    _tapWindow = Timer(_secondTapWindow, () => _lastTap = null);
    if (second && (at - last).distance <= _secondTapSlop) {
      _zoomAround(at, _secondTapZoom);
      return;
    }
    final p = _projection;
    final hit = p.unproject(at);
    if (hit == null) {
      widget.onMiss?.call();
      return;
    }
    if (widget.onRegionTap != null && widget.marks.tappable.isNotEmpty) {
      final id = GlobeHit.regionAt(
        base: widget.data,
        overlay: widget.overlay,
        tappable: widget.marks.tappable,
        lat: hit.lat,
        lng: hit.lng,
        haloDeg: widget.haloPx / p.radius / _deg,
        anyRegion: widget.tapAnyRegion,
      );
      if (id != null) {
        widget.onRegionTap!(id);
        return;
      }
    }
    if (widget.onPointTap != null) {
      widget.onPointTap!(hit.lat, hit.lng);
      return;
    }
    widget.onMiss?.call();
  }

  void _zoomBy(double factor) {
    final cam = _ctrl.camera;
    _ctrl.flyTo(cam.copyWith(zoom: cam.zoom * factor), animate: context.motion.structure);
  }

  void _zoomAround(Offset focal, double factor) {
    final target = _ctrl.zoomedTo(_ctrl.camera.zoom * factor, focal: focal, viewport: _size);
    _ctrl.flyTo(target, animate: context.motion.structure);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final motion = context.motion;
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: _tapUp,
                onScaleStart: _scaleStart,
                onScaleUpdate: _scaleUpdate,
                onScaleEnd: _scaleEnd,
                child: RepaintBoundary(
                  child: CustomPaint(
                    isComplex: true,
                    willChange: true,
                    painter: GlobePainter(
                      data: widget.data,
                      overlay: widget.overlay,
                      controller: _ctrl,
                      marks: widget.marks,
                      style: GlobeStyle.of(context),
                      shader: _shaderFor(widget.surface),
                      surface: widget.surface,
                      showGraticule: widget.showGraticule && motion.decor,
                    ),
                  ),
                ),
              ),
            ),
            // Fixed to the trailing-right corner on purpose: a globe is not mirrored in RTL.
            if (widget.zoomButtons)
              Positioned(
                right: 8,
                bottom: 8,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ZoomButton(
                      icon: LammaIcons.add,
                      label: l10n.globeZoomIn,
                      color: c,
                      onTap: () => _zoomBy(1.6),
                    ),
                    const SizedBox(height: 8),
                    _ZoomButton(
                      icon: LammaIcons.remove,
                      label: l10n.globeZoomOut,
                      color: c,
                      onTap: () => _zoomBy(1 / 1.6),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ZoomButton extends StatelessWidget {
  const _ZoomButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final LammaColors color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Squishy(
    onTap: onTap,
    semanticLabel: label,
    child: Container(
      width: 40,
      height: 40,
      decoration: ShapeDecoration(
        color: color.surfaceRaised,
        shape: CircleBorder(side: BorderSide(color: color.outlineStrong)),
      ),
      child: Icon(icon, color: color.textPrimary),
    ),
  );
}
