import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import 'globe_controller.dart';
import 'globe_data.dart';
import 'globe_projection.dart';

/// A latitude/longitude in degrees.
@immutable
class GlobePoint {
  const GlobePoint(this.lat, this.lng);

  final double lat;
  final double lng;

  @override
  bool operator ==(Object other) => other is GlobePoint && other.lat == lat && other.lng == lng;

  @override
  int get hashCode => Object.hash(lat, lng);
}

/// The shortest way between two places over the sphere, as [steps] + 1 points.
List<GlobePoint> greatCircle(GlobePoint a, GlobePoint b, {int steps = 48}) {
  const deg = math.pi / 180;
  (double, double, double) unit(GlobePoint p) => (
    math.cos(p.lat * deg) * math.cos(p.lng * deg),
    math.cos(p.lat * deg) * math.sin(p.lng * deg),
    math.sin(p.lat * deg),
  );
  final (ax, ay, az) = unit(a);
  final (bx, by, bz) = unit(b);
  final angle = math.acos((ax * bx + ay * by + az * bz).clamp(-1.0, 1.0));
  final sine = math.sin(angle);
  // The same place, or its very opposite, where every way is as short.
  if (sine < 1e-6) return [a, b];
  return [
    for (var i = 0; i <= steps; i++)
      if ((math.sin((1 - i / steps) * angle) / sine, math.sin(i / steps * angle) / sine) case (
        final u,
        final v,
      ))
        GlobePoint(
          math.asin((u * az + v * bz).clamp(-1.0, 1.0)) / deg,
          math.atan2(u * ay + v * by, u * ax + v * bx) / deg,
        ),
  ];
}

/// A pin someone dropped, shown with the others once answers are in.
@immutable
class GlobePin {
  const GlobePin(this.at, this.label, {this.mine = false});

  final GlobePoint at;

  /// A character or two in the head of the pin: its place in the list beside the globe.
  final String label;

  /// The viewer's own pin, drawn over the rest in its own colour.
  final bool mine;

  @override
  bool operator ==(Object other) =>
      other is GlobePin && other.at == at && other.label == label && other.mine == mine;

  @override
  int get hashCode => Object.hash(at, label, mine);
}

/// What the quiz layer wants highlighted on top of the base map.
@immutable
class GlobeMarks {
  const GlobeMarks({
    this.tappable = const {},
    this.answered = const {},
    this.selectedId,
    this.pin,
    this.revealPoint,
    this.pins = const [],
  });

  /// Regions the player may pick. Hit-tested only: they look like the rest of the map until
  /// answered or selected, so nothing on the globe hints at the answer.
  final Set<String> tappable;

  /// Region id → verdict; null = waiting for the server (or picked, in a match).
  /// May name a region outside [tappable]: a wrong pick on any land is painted too.
  final Map<String, bool?> answered;
  final String? selectedId;
  final GlobePoint? pin;

  /// The right place. A line joins it to [pin] and to each of [pins].
  final GlobePoint? revealPoint;

  /// Everyone's pins, for a room's reveal.
  final List<GlobePin> pins;

  @override
  bool operator ==(Object other) =>
      other is GlobeMarks &&
      listEquals(other.pins, pins) &&
      setEquals(other.tappable, tappable) &&
      mapEquals(other.answered, answered) &&
      other.selectedId == selectedId &&
      other.pin == pin &&
      other.revealPoint == revealPoint;

  @override
  int get hashCode =>
      Object.hash(tappable.length, answered.length, selectedId, pin, revealPoint, pins.length);
}

/// The shader-drawn sphere: a compiled program and the equirectangular texture.
@immutable
class GlobeSurface {
  const GlobeSurface({required this.program, required this.texture, this.textureLow});

  final ui.FragmentProgram program;
  final ui.Image texture;

  /// Half-size texture for small discs, where the full one would shimmer.
  final ui.Image? textureLow;

  /// The texture whose size suits a disc of [diameter] pixels.
  ui.Image textureFor(double diameter) =>
      textureLow != null && diameter < 500 ? textureLow! : texture;

  @override
  bool operator ==(Object other) =>
      other is GlobeSurface &&
      identical(other.program, program) &&
      identical(other.texture, texture) &&
      identical(other.textureLow, textureLow);

  @override
  int get hashCode => Object.hash(program, texture, textureLow);
}

/// Colours of the globe, all from the theme tokens.
@immutable
class GlobeStyle {
  const GlobeStyle({
    required this.ocean,
    required this.oceanDeep,
    required this.land,
    required this.landStroke,
    required this.overlayStroke,
    required this.correct,
    required this.wrong,
    required this.selected,
    required this.selectedStroke,
    required this.limb,
    required this.atmosphere,
    required this.graticule,
    required this.pin,
    required this.pinRing,
    required this.peerPin,
    required this.onPeerPin,
    required this.link,
    required this.reveal,
    required this.textureTint,
    required this.textureTintAmount,
  });

  factory GlobeStyle.of(BuildContext context) {
    final c = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    Color over(Color base, Color top, double a) =>
        Color.alphaBlend(top.withValues(alpha: top.a * a), base);
    return GlobeStyle(
      ocean: over(c.surface, c.saffron, 0.22),
      oceanDeep: over(c.surface, c.saffronDeep, 0.5),
      land: c.surfaceRaised,
      landStroke: c.outlineStrong,
      overlayStroke: c.outlineStrong,
      correct: c.correct.withValues(alpha: c.correct.a * 0.7),
      wrong: c.wrong.withValues(alpha: c.wrong.a * 0.6),
      selected: c.coin.withValues(alpha: c.coin.a * 0.6),
      selectedStroke: c.coinShade,
      limb: c.outlineStrong,
      atmosphere: c.saffron,
      graticule: c.outline.withValues(alpha: c.outline.a * 0.5),
      pin: c.coral,
      pinRing: c.surface,
      peerPin: c.surface,
      onPeerPin: c.textPrimary,
      link: c.textPrimary.withValues(alpha: 0.55),
      reveal: c.correct,
      textureTint: c.canvas,
      textureTintAmount: dark ? 0.45 : 0.25,
    );
  }

  final Color ocean;
  final Color oceanDeep;
  final Color land;
  final Color landStroke;
  final Color overlayStroke;
  final Color correct;
  final Color wrong;
  final Color selected;
  final Color selectedStroke;
  final Color limb;
  final Color atmosphere;
  final Color graticule;
  final Color pin;
  final Color pinRing;

  /// Another player's pin, what is written on it, and the line from a pin to the right place.
  final Color peerPin;
  final Color onPeerPin;
  final Color link;
  final Color reveal;
  final Color textureTint;
  final double textureTintAmount;

  List<Object> get _fields => [
    ocean,
    oceanDeep,
    land,
    landStroke,
    overlayStroke,
    correct,
    wrong,
    selected,
    selectedStroke,
    limb,
    atmosphere,
    graticule,
    pin,
    pinRing,
    peerPin,
    onPeerPin,
    link,
    reveal,
    textureTint,
    textureTintAmount,
  ];

  @override
  bool operator ==(Object other) => other is GlobeStyle && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);
}

/// Paints the globe for the controller's camera: atmosphere, sphere (shader or
/// vector), graticule, inert regions, overlay, the quiz marks, limb, pins.
class GlobePainter extends CustomPainter {
  GlobePainter({
    required this.data,
    required this.controller,
    required this.marks,
    required this.style,
    this.overlay,
    this.shader,
    this.surface,
    this.showGraticule = true,
  }) : super(repaint: controller);

  final GlobeData data;
  final GlobeData? overlay;
  final GlobeController controller;
  final GlobeMarks marks;
  final GlobeStyle style;
  final ui.FragmentShader? shader;
  final GlobeSurface? surface;
  final bool showGraticule;

  /// Vertices projected by the last paint (profiling aid).
  static int debugLastVertexCount = 0;

  static Paint _stroke(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    final p = GlobeProjection(camera: controller.camera, size: size);
    final c = p.center;
    final r = p.radius;
    // Zoomed far in the disc is thousands of pixels wide: the glow, the clip
    // and the limb all lie off screen, and the sphere is drawn as the viewport.
    final full = p.fillsViewport;
    var vertices = 0;

    if (!full) {
      final glowR = r + 12;
      canvas.drawCircle(
        c,
        glowR,
        Paint()
          ..shader = ui.Gradient.radial(
            c,
            glowR,
            [
              style.atmosphere.withValues(alpha: style.atmosphere.a * 0.35),
              style.atmosphere.withValues(alpha: 0),
            ],
            [r / glowR, 1],
          ),
      );
    }

    canvas.save();
    if (!full) canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r)));
    final textured = shader != null && surface != null;
    if (textured) {
      _paintSphere(canvas, p);
    } else {
      final ocean = Paint()
        ..shader = ui.Gradient.radial(Offset(c.dx - r * 0.3, c.dy - r * 0.3), r * 1.4, [
          style.ocean,
          style.oceanDeep,
        ]);
      if (full) {
        canvas.drawRect(Offset.zero & size, ocean);
      } else {
        canvas.drawCircle(c, r, ocean);
      }
    }

    if (showGraticule) {
      final g = Path();
      for (final line in GlobeGraticule.lines) {
        p.appendPolyline(g, line);
      }
      canvas.drawPath(g, _stroke(style.graticule, 0.6));
    }

    final overlayIds = overlay?.byId;
    bool marked(String id) => marks.answered.containsKey(id) || id == marks.selectedId;
    final base = Path()..fillType = PathFillType.evenOdd;
    for (final region in data.regions) {
      final drawnAsMark = marked(region.id) && overlayIds?[region.id] == null;
      if (drawnAsMark || !p.mayShow(region)) continue;
      for (final ring in region.rings) {
        if (p.mayShowRing(ring) && p.appendRing(base, ring.xyz)) vertices += ring.length;
      }
    }
    if (!textured) canvas.drawPath(base, Paint()..color = style.land);
    canvas.drawPath(base, _stroke(style.landStroke, 0.8));

    final ov = overlay;
    if (ov != null) {
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final region in ov.regions) {
        if (marked(region.id) || !p.mayShow(region)) continue;
        for (final ring in region.rings) {
          if (p.mayShowRing(ring) && p.appendRing(path, ring.xyz)) vertices += ring.length;
        }
      }
      if (!textured) canvas.drawPath(path, Paint()..color = style.land);
      canvas.drawPath(path, _stroke(style.overlayStroke, 0.8));
    }

    for (final id in {...marks.answered.keys, ?marks.selectedId}.where(marked)) {
      final region = ov?.byId[id] ?? data.byId[id];
      if (region == null || !p.mayShow(region)) continue;
      final path = Path()..fillType = PathFillType.evenOdd;
      final b = [
        double.infinity,
        double.infinity,
        double.negativeInfinity,
        double.negativeInfinity,
      ];
      var any = false;
      for (final ring in region.rings) {
        if (p.mayShowRing(ring) && p.appendRing(path, ring.xyz, b)) {
          any = true;
          vertices += ring.length;
        }
      }
      if (!any) continue;
      final fill = switch (marks.answered[id]) {
        true => style.correct,
        false => style.wrong,
        null => style.selected,
      };
      final width = marks.answered.containsKey(id) ? 1.5 : 2.5;
      canvas
        ..drawPath(path, Paint()..color = fill)
        ..drawPath(path, _stroke(style.selectedStroke, width));
      // A verdict on an island smaller than a few pixels still needs to be seen.
      if (b[2] - b[0] < 4 && b[3] - b[1] < 4) {
        final at = Offset((b[0] + b[2]) / 2, (b[1] + b[3]) / 2);
        canvas.drawCircle(at, 3, Paint()..color = style.selectedStroke);
      }
    }
    canvas.restore();
    if (!full) canvas.drawCircle(c, r, _stroke(style.limb, 1.5));

    final right = marks.revealPoint;
    if (right != null) {
      for (final q in marks.pins) {
        _link(canvas, p, q.at, right, q.mine ? 2.5 : 1.25);
      }
      if (marks.pin case final own?) _link(canvas, p, own, right, 2.5);
    }
    _dot(canvas, p, right, style.reveal, style.pinRing, 8);
    for (final q in marks.pins) {
      if (!q.mine) _pin(canvas, p, q.at, style.peerPin, style.onPeerPin, q.label);
    }
    for (final q in marks.pins) {
      if (q.mine) _pin(canvas, p, q.at, style.pin, style.pinRing, q.label);
    }
    if (marks.pin case final own?) _pin(canvas, p, own, style.pin, style.pinRing, null);
    debugLastVertexCount = vertices;
  }

  /// The shortest way over the sphere between two points, as far as it is on this side.
  void _link(Canvas canvas, GlobeProjection p, GlobePoint a, GlobePoint b, double width) {
    final path = Path();
    var pen = false;
    for (final at in greatCircle(a, b)) {
      final (pos, depth) = p.projectLatLng(at.lat, at.lng);
      if (depth <= 0) {
        pen = false;
      } else if (pen) {
        path.lineTo(pos.dx, pos.dy);
      } else {
        path.moveTo(pos.dx, pos.dy);
        pen = true;
      }
    }
    canvas.drawPath(path, _stroke(style.link, width));
  }

  static const double _pinHead = 11;
  static const double _pinRise = 24;

  /// A map pin standing on [at]: its tip is the place, its head carries [label] or a dot.
  void _pin(Canvas canvas, GlobeProjection p, GlobePoint at, Color fill, Color on, String? label) {
    final (tip, depth) = p.projectLatLng(at.lat, at.lng);
    if (depth <= 0) return;
    final head = tip.translate(0, -_pinRise);
    final body = Path()
      ..moveTo(tip.dx, tip.dy)
      ..quadraticBezierTo(head.dx - _pinHead, head.dy + _pinHead, head.dx - _pinHead, head.dy)
      ..arcToPoint(head.translate(_pinHead, 0), radius: const Radius.circular(_pinHead))
      ..quadraticBezierTo(head.dx + _pinHead, head.dy + _pinHead, tip.dx, tip.dy)
      ..close();
    canvas
      ..drawPath(body, _stroke(style.pinRing, 4))
      ..drawPath(body, Paint()..color = fill)
      ..drawPath(body, _stroke(style.landStroke, 1));
    if (label == null) {
      canvas.drawCircle(head, 4, Paint()..color = on);
      return;
    }
    final text = TextPainter(
      text: TextSpan(
        text: label,
        style: LammaType.labelSm.copyWith(color: on, height: 1, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text
      ..paint(canvas, head.translate(-text.width / 2, -text.height / 2))
      ..dispose();
  }

  void _dot(Canvas canvas, GlobeProjection p, GlobePoint? at, Color fill, Color ring, double r) {
    if (at == null) return;
    final (pos, depth) = p.projectLatLng(at.lat, at.lng);
    if (depth <= 0) return;
    canvas
      ..drawCircle(pos, r + 2, Paint()..color = ring)
      ..drawCircle(pos, r, Paint()..color = fill);
  }

  void _paintSphere(Canvas canvas, GlobeProjection p) {
    final s = shader!;
    s
      ..setFloat(0, p.cx)
      ..setFloat(1, p.cy)
      ..setFloat(2, p.radius)
      // Columns of the view matrix: the shader applies its transpose.
      ..setFloat(3, p.m00)
      ..setFloat(4, p.m10)
      ..setFloat(5, p.m20)
      ..setFloat(6, p.m01)
      ..setFloat(7, p.m11)
      ..setFloat(8, p.m21)
      ..setFloat(9, p.m02)
      ..setFloat(10, p.m12)
      ..setFloat(11, p.m22)
      // Light from the upper left, toward the viewer, in (depth, right, up).
      ..setFloat(12, 0.72)
      ..setFloat(13, -0.42)
      ..setFloat(14, 0.55)
      ..setFloat(15, style.atmosphere.r)
      ..setFloat(16, style.atmosphere.g)
      ..setFloat(17, style.atmosphere.b)
      ..setFloat(18, 0.35)
      ..setFloat(19, style.textureTint.r)
      ..setFloat(20, style.textureTint.g)
      ..setFloat(21, style.textureTint.b)
      ..setFloat(22, style.textureTintAmount);
    final tex = surface!.textureFor(p.radius * 2);
    s
      ..setFloat(23, tex.width.toDouble())
      ..setFloat(24, tex.height.toDouble())
      ..setImageSampler(0, tex);
    final paint = Paint()..shader = s;
    if (p.fillsViewport) {
      canvas.drawRect(Offset.zero & p.size, paint);
    } else {
      canvas.drawCircle(p.center, p.radius + 1, paint);
    }
  }

  @override
  bool shouldRepaint(GlobePainter old) =>
      old.data != data ||
      old.overlay != overlay ||
      old.controller != controller ||
      old.marks != marks ||
      old.style != style ||
      old.shader != shader ||
      old.surface != surface ||
      old.showGraticule != showGraticule;
}
