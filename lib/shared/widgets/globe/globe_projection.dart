import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'globe_data.dart';

const double _deg = math.pi / 180;

/// Where the globe looks: the latitude/longitude under the disc centre and
/// how far in. No roll, so north stays up.
@immutable
class GlobeCamera {
  const GlobeCamera({required this.lat, required this.lng, this.zoom = 1});

  /// Frames a set of regions: their extent fills [fill] of the disc radius.
  ///
  /// The extent is an upper bound (each region's centre distance plus its own
  /// radius), so the regions themselves cover less than [fill]; at 0.6 Egypt's
  /// governorates opened as a quarter of the screen.
  factory GlobeCamera.framing(GlobeBounds b, {double fill = 0.85}) {
    final theta = b.radiusDeg.clamp(0.5, 90.0) * _deg;
    final zoom = (fill / math.sin(theta)).clamp(minZoom, zoomCeiling);
    return GlobeCamera(lat: b.lat, lng: b.lng, zoom: zoom).clamped(maxZoom: zoomCeiling);
  }

  static const double minZoom = 1;

  /// How far in the whole-world view goes, and how much closer than its
  /// opening view a framed map may get ([zoomLimitFor]).
  static const double maxZoom = 8;

  /// The map files store degrees in 0.01° steps: past this zoom a step is
  /// wider than a pixel on a phone and borders turn into stairs.
  static const double zoomCeiling = 40;
  static const double maxLat = 85;

  /// The zoom limit of a map that opens at [openingZoom]: [maxZoom] times
  /// closer, never less than the world view's own limit.
  static double zoomLimitFor(double openingZoom) =>
      (openingZoom * maxZoom).clamp(maxZoom, zoomCeiling);

  final double lat;
  final double lng;
  final double zoom;

  GlobeCamera copyWith({double? lat, double? lng, double? zoom}) =>
      GlobeCamera(lat: lat ?? this.lat, lng: lng ?? this.lng, zoom: zoom ?? this.zoom);

  GlobeCamera clamped({double maxZoom = GlobeCamera.maxZoom}) => GlobeCamera(
    lat: lat.clamp(-maxLat, maxLat),
    lng: wrapLng(lng),
    zoom: zoom.clamp(minZoom, maxZoom),
  );

  static double wrapLng(double lng) {
    if (lng >= -180 && lng <= 180) return lng;
    var l = (lng + 180) % 360;
    if (l < 0) l += 360;
    return l - 180;
  }

  @override
  bool operator ==(Object other) =>
      other is GlobeCamera && other.lat == lat && other.lng == lng && other.zoom == zoom;

  @override
  int get hashCode => Object.hash(lat, lng, zoom);

  @override
  String toString() => 'GlobeCamera($lat, $lng, ×$zoom)';
}

/// Orthographic projection of unit vectors for one camera and viewport.
///
/// `M` rows are the view direction `c`, east `e` and north `n` at the centre:
/// `d = c·p` (depth, visible when > 0), `u = e·p` (right), `v = n·p` (up).
class GlobeProjection {
  GlobeProjection({required this.camera, required this.size, this.inset = 12})
    : cx = size.width / 2,
      cy = size.height / 2,
      radius =
          (math.min(size.width, size.height) / 2 - inset).clamp(1.0, double.infinity) *
          camera.zoom {
    final phi = camera.lat * _deg;
    final lam = camera.lng * _deg;
    final cp = math.cos(phi);
    final sp = math.sin(phi);
    final cl = math.cos(lam);
    final sl = math.sin(lam);
    m00 = cp * cl;
    m01 = cp * sl;
    m02 = sp;
    m10 = -sl;
    m11 = cl;
    m12 = 0;
    m20 = -sp * cl;
    m21 = -sp * sl;
    m22 = cp;
  }

  final GlobeCamera camera;
  final Size size;
  final double inset;
  final double cx;
  final double cy;

  /// Disc radius in pixels (zoom included).
  final double radius;

  late final double m00;
  late final double m01;
  late final double m02;
  late final double m10;
  late final double m11;
  late final double m12;
  late final double m20;
  late final double m21;
  late final double m22;

  Offset get center => Offset(cx, cy);

  double depth(double x, double y, double z) => m00 * x + m01 * y + m02 * z;

  Offset project(double x, double y, double z) =>
      Offset(cx + radius * (m10 * x + m11 * y), cy - radius * (m20 * x + m21 * y + m22 * z));

  /// Screen point and depth of a latitude/longitude in degrees.
  (Offset, double) projectLatLng(double lat, double lng) {
    final c = math.cos(lat * _deg);
    final x = c * math.cos(lng * _deg);
    final y = c * math.sin(lng * _deg);
    final z = math.sin(lat * _deg);
    return (project(x, y, z), depth(x, y, z));
  }

  /// The latitude/longitude under a screen point, or null off the disc.
  ({double lat, double lng})? unproject(Offset p) {
    final u = (p.dx - cx) / radius;
    final v = (cy - p.dy) / radius;
    final r2 = u * u + v * v;
    if (r2 > 1) return null;
    final d = math.sqrt(1 - r2);
    final x = m00 * d + m10 * u + m20 * v;
    final y = m01 * d + m11 * u + m21 * v;
    final z = m02 * d + m12 * u + m22 * v;
    return (lat: math.asin(z.clamp(-1.0, 1.0)) / _deg, lng: math.atan2(y, x) / _deg);
  }

  /// Whether the disc covers the whole viewport (zoomed far in), so nothing
  /// around it can be seen.
  bool get fillsViewport {
    final dx = math.max(cx, size.width - cx);
    final dy = math.max(cy, size.height - cy);
    return dx * dx + dy * dy < radius * radius;
  }

  /// Whether any part of a region can be drawn inside the viewport.
  bool mayShow(GlobeRegion r) =>
      r.fullRadiusDeg >= 90 || _capMayShow(r.cx, r.cy, r.cz, r.fullRadiusDeg * _deg);

  /// Whether any part of a ring can be drawn inside the viewport.
  bool mayShowRing(GlobeRing ring) {
    final c = ring.cap;
    return _capMayShow(c.x, c.y, c.z, c.radius);
  }

  /// Whether a spherical cap (centre unit vector, angular radius [rho] in
  /// radians) can put anything inside the viewport, as [appendRing] draws it.
  bool _capMayShow(double x, double y, double z, double rho) {
    if (rho >= math.pi / 2) return true;
    final d = depth(x, y, z);
    if (d < -math.sin(rho)) return false;
    // An orthographic projection never lengthens a distance, so the whole cap
    // projects within the chord 2·sin(ρ/2) of its projected centre.
    final u = m10 * x + m11 * y;
    final v = m20 * x + m21 * y + m22 * z;
    final reach = 2 * math.sin(rho / 2);
    var left = u - reach;
    var right = u + reach;
    var bottom = v - reach;
    var top = v + reach;
    if (d < math.sin(rho)) {
      // Part of the cap is behind the limb, and appendRing draws those
      // vertices on the limb in the direction they project to: an arc around
      // the centre's direction, held by a disc on the limb.
      final len = math.sqrt(u * u + v * v);
      if (len <= reach) return true;
      const limb = 1.002;
      final half = 2 * limb * math.sin(math.asin(reach / len) / 2);
      final mu = u / len * limb;
      final mv = v / len * limb;
      left = math.min(left, mu - half);
      right = math.max(right, mu + half);
      bottom = math.min(bottom, mv - half);
      top = math.max(top, mv + half);
    }
    const pad = 4.0;
    return cx + radius * right + pad >= 0 &&
        cx + radius * left - pad <= size.width &&
        cy - radius * bottom + pad >= 0 &&
        cy - radius * top - pad <= size.height;
  }

  /// Appends a ring to [path]. Hidden vertices snap to the limb so the visible
  /// part keeps its outline; returns false (and appends nothing) when the whole
  /// ring faces away. Writes the projected bounding box into [bounds] when given.
  bool appendRing(Path path, Float32List xyz, [List<double>? bounds]) {
    final n = xyz.length ~/ 3;
    if (n < 3) return false;
    var any = false;
    for (var i = 0; i < n; i++) {
      if (m00 * xyz[i * 3] + m01 * xyz[i * 3 + 1] + m02 * xyz[i * 3 + 2] > 0) {
        any = true;
        break;
      }
    }
    if (!any) return false;
    for (var i = 0; i < n; i++) {
      final x = xyz[i * 3];
      final y = xyz[i * 3 + 1];
      final z = xyz[i * 3 + 2];
      final d = m00 * x + m01 * y + m02 * z;
      var u = m10 * x + m11 * y;
      var v = m20 * x + m21 * y + m22 * z;
      if (d <= 0) {
        final len = math.sqrt(u * u + v * v);
        if (len < 1e-9) {
          u = 1.002;
          v = 0;
        } else {
          u = u / len * 1.002;
          v = v / len * 1.002;
        }
      }
      final sx = cx + radius * u;
      final sy = cy - radius * v;
      if (i == 0) {
        path.moveTo(sx, sy);
      } else {
        path.lineTo(sx, sy);
      }
      if (bounds != null) {
        if (sx < bounds[0]) bounds[0] = sx;
        if (sy < bounds[1]) bounds[1] = sy;
        if (sx > bounds[2]) bounds[2] = sx;
        if (sy > bounds[3]) bounds[3] = sy;
      }
    }
    path.close();
    return true;
  }

  /// Appends the visible runs of a polyline (graticule).
  void appendPolyline(Path path, Float32List xyz) {
    final n = xyz.length ~/ 3;
    var pen = false;
    for (var i = 0; i < n; i++) {
      final x = xyz[i * 3];
      final y = xyz[i * 3 + 1];
      final z = xyz[i * 3 + 2];
      if (m00 * x + m01 * y + m02 * z <= 0) {
        pen = false;
        continue;
      }
      final sx = cx + radius * (m10 * x + m11 * y);
      final sy = cy - radius * (m20 * x + m21 * y + m22 * z);
      if (pen) {
        path.lineTo(sx, sy);
      } else {
        path.moveTo(sx, sy);
        pen = true;
      }
    }
  }

  /// Drag of [dx], [dy] pixels → camera delta in degrees (content follows the finger).
  ({double dLat, double dLng}) dragDelta(double dx, double dy) {
    final cos = math.max(math.cos(camera.lat * _deg), 0.3);
    return (dLat: dy / radius / _deg, dLng: -dx / (radius * cos) / _deg);
  }
}

/// Tap resolution over tappable regions, in lat/lng space.
abstract final class GlobeHit {
  /// The tappable region under a point, else the nearest one within [haloDeg].
  ///
  /// With [anyRegion], land that is not tappable answers too (a wrong pick must
  /// register), so the halo only reaches out from the sea: it never pulls a tap
  /// on a neighbouring country onto a tappable one.
  static String? regionAt({
    required GlobeData base,
    required Iterable<String> tappable,
    required double lat,
    required double lng,
    GlobeData? overlay,
    double haloDeg = 0,
    bool anyRegion = false,
  }) {
    final ids = tappable.toList();
    GlobeRegion? resolve(String id) => overlay?.byId[id] ?? base.byId[id];
    for (final id in ids) {
      final r = resolve(id);
      if (r != null && r.contains(lng, lat)) return id;
    }
    if (anyRegion) {
      for (final r in [...?overlay?.regions, ...base.regions]) {
        if (r.contains(lng, lat)) return r.id;
      }
    }
    if (haloDeg <= 0) return null;
    final c = math.cos(lat * _deg);
    final x = c * math.cos(lng * _deg);
    final y = c * math.sin(lng * _deg);
    final z = math.sin(lat * _deg);
    String? best;
    var bestDeg = haloDeg;
    for (final id in ids) {
      final r = resolve(id);
      if (r == null) continue;
      // Cheap reject: farther than the halo from the region's bounding circle.
      final dc = (x * r.cx + y * r.cy + z * r.cz).clamp(-1.0, 1.0);
      if (math.acos(dc) / _deg - r.fullRadiusDeg > haloDeg) continue;
      final d = r.distanceDeg(x, y, z);
      if (d < bestDeg) {
        bestDeg = d;
        best = id;
      }
    }
    return best;
  }
}
