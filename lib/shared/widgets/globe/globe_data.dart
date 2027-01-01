import 'dart:math' as math;
import 'dart:typed_data';

const double _deg = math.pi / 180;

/// One closed ring of a region: degrees for hit testing, unit vectors for drawing.
class GlobeRing {
  GlobeRing({required this.lngLat, required this.isHole}) : xyz = _unitVectors(lngLat);

  /// `[lng0, lat0, lng1, lat1, …]` in degrees; the ring closes implicitly.
  final Float32List lngLat;

  /// `[x0, y0, z0, …]`: `x = cosφ·cosλ, y = cosφ·sinλ, z = sinφ`.
  final Float32List xyz;
  final bool isHole;

  /// A cap holding every vertex: the mean direction and the angle (radians)
  /// to the farthest vertex. Lets a zoomed-in view skip rings off screen.
  late final ({double x, double y, double z, double radius}) cap = _capOf(xyz);

  int get length => lngLat.length ~/ 2;

  static ({double x, double y, double z, double radius}) _capOf(Float32List xyz) {
    var x = 0.0;
    var y = 0.0;
    var z = 0.0;
    for (var i = 0; i < xyz.length; i += 3) {
      x += xyz[i];
      y += xyz[i + 1];
      z += xyz[i + 2];
    }
    final n = math.sqrt(x * x + y * y + z * z);
    if (n < 1e-9) return (x: 0, y: 0, z: 1, radius: math.pi);
    x /= n;
    y /= n;
    z /= n;
    var nearest = 1.0;
    for (var i = 0; i < xyz.length; i += 3) {
      nearest = math.min(nearest, x * xyz[i] + y * xyz[i + 1] + z * xyz[i + 2]);
    }
    return (x: x, y: y, z: z, radius: math.acos(nearest.clamp(-1.0, 1.0)));
  }

  static Float32List _unitVectors(Float32List lngLat) {
    final n = lngLat.length ~/ 2;
    final out = Float32List(n * 3);
    for (var i = 0; i < n; i++) {
      final lng = lngLat[i * 2] * _deg;
      final lat = lngLat[i * 2 + 1] * _deg;
      final c = math.cos(lat);
      out[i * 3] = c * math.cos(lng);
      out[i * 3 + 1] = c * math.sin(lng);
      out[i * 3 + 2] = math.sin(lat);
    }
    return out;
  }

  /// Even-odd ray cast in lng/lat space (Natural Earth rings never cross ±180).
  bool contains(double lng, double lat) {
    var inside = false;
    final ll = lngLat;
    final n = ll.length ~/ 2;
    for (var i = 0, j = n - 1; i < n; j = i++) {
      final xi = ll[i * 2];
      final yi = ll[i * 2 + 1];
      final xj = ll[j * 2];
      final yj = ll[j * 2 + 1];
      if ((yi > lat) != (yj > lat) && lng < (xj - xi) * (lat - yi) / (yj - yi) + xi) {
        inside = !inside;
      }
    }
    return inside;
  }
}

/// A country or subdivision: its rings, a centre on the mainland and two
/// angular radii (mainland only, and every part) used for framing and culling.
class GlobeRegion {
  GlobeRegion({
    required this.id,
    required this.rings,
    required this.centerLat,
    required this.centerLng,
    required this.mainRadiusDeg,
    required this.fullRadiusDeg,
    required this.minLng,
    required this.minLat,
    required this.maxLng,
    required this.maxLat,
  }) : cx = math.cos(centerLat * _deg) * math.cos(centerLng * _deg),
       cy = math.cos(centerLat * _deg) * math.sin(centerLng * _deg),
       cz = math.sin(centerLat * _deg);

  final String id;
  final List<GlobeRing> rings;
  final double centerLat;
  final double centerLng;
  final double mainRadiusDeg;
  final double fullRadiusDeg;
  final double minLng;
  final double minLat;
  final double maxLng;
  final double maxLat;

  /// Unit vector of the centre.
  final double cx;
  final double cy;
  final double cz;

  int get vertexCount => rings.fold(0, (n, r) => n + r.length);

  /// Holes toggle the even-odd parity on their own, so every ring takes part.
  bool contains(double lng, double lat) {
    if (lng < minLng || lng > maxLng || lat < minLat || lat > maxLat) return false;
    var inside = false;
    for (final r in rings) {
      if (r.contains(lng, lat)) inside = !inside;
    }
    return inside;
  }

  /// Smallest central angle (degrees) from a unit vector to any vertex.
  double distanceDeg(double x, double y, double z) {
    var best = -1.0;
    for (final r in rings) {
      final v = r.xyz;
      for (var i = 0; i < v.length; i += 3) {
        final d = v[i] * x + v[i + 1] * y + v[i + 2] * z;
        if (d > best) best = d;
      }
    }
    return math.acos(best.clamp(-1.0, 1.0)) / _deg;
  }
}

/// Centre and angular extent of a set of regions, for framing the camera.
class GlobeBounds {
  const GlobeBounds({required this.lat, required this.lng, required this.radiusDeg});

  /// The smallest view that holds every one of [points] (latitude, longitude), never closer
  /// than [minRadiusDeg], so a place keeps the land around it.
  factory GlobeBounds.around(Iterable<(double, double)> points, {double minRadiusDeg = 5}) {
    var x = 0.0;
    var y = 0.0;
    var z = 0.0;
    final units = [
      for (final (lat, lng) in points)
        (
          math.cos(lat * _deg) * math.cos(lng * _deg),
          math.cos(lat * _deg) * math.sin(lng * _deg),
          math.sin(lat * _deg),
        ),
    ];
    for (final (ux, uy, uz) in units) {
      x += ux;
      y += uy;
      z += uz;
    }
    final n = math.sqrt(x * x + y * y + z * z);
    if (n < 1e-9) return const GlobeBounds(lat: 0, lng: 0, radiusDeg: 90);
    x /= n;
    y /= n;
    z /= n;
    var radius = 0.0;
    for (final (ux, uy, uz) in units) {
      radius = math.max(radius, math.acos((x * ux + y * uy + z * uz).clamp(-1.0, 1.0)) / _deg);
    }
    return GlobeBounds(
      lat: math.asin(z) / _deg,
      lng: math.atan2(y, x) / _deg,
      // A little room, for the pin that stands on the edge.
      radiusDeg: math.max(radius * 1.25, minRadiusDeg),
    );
  }

  final double lat;
  final double lng;
  final double radiusDeg;
}

/// A decoded `assets/maps/globe/<slug>.bin` (format: tool/maps/build_maps.py).
class GlobeData {
  GlobeData(this.regions) : byId = {for (final r in regions) r.id: r};

  factory GlobeData.decode(ByteData b) {
    const le = Endian.little;
    if (b.lengthInBytes < 4 ||
        String.fromCharCodes([b.getUint8(0), b.getUint8(1), b.getUint8(2), b.getUint8(3)]) !=
            magic) {
      throw const FormatException('not a globe file');
    }
    var o = 4;
    final count = b.getUint16(o, le);
    o += 2 + 16; // region count, file bbox (unused)
    final regions = <GlobeRegion>[];
    for (var r = 0; r < count; r++) {
      final idLen = b.getUint8(o++);
      final id = String.fromCharCodes([for (var i = 0; i < idLen; i++) b.getUint8(o + i)]);
      o += idLen;
      final centerLng = b.getFloat32(o, le);
      final centerLat = b.getFloat32(o + 4, le);
      final mainR = b.getFloat32(o + 8, le);
      final fullR = b.getFloat32(o + 12, le);
      final minLng = b.getFloat32(o + 16, le);
      final minLat = b.getFloat32(o + 20, le);
      final maxLng = b.getFloat32(o + 24, le);
      final maxLat = b.getFloat32(o + 28, le);
      o += 32;
      final ringCount = b.getUint16(o, le);
      o += 2;
      final rings = <GlobeRing>[];
      for (var k = 0; k < ringCount; k++) {
        final isHole = b.getUint8(o) == 1;
        final n = b.getUint16(o + 1, le);
        o += 3;
        final ll = Float32List(n * 2);
        for (var i = 0; i < n * 2; i++) {
          ll[i] = b.getInt16(o, le) / 100;
          o += 2;
        }
        rings.add(GlobeRing(lngLat: ll, isHole: isHole));
      }
      regions.add(
        GlobeRegion(
          id: id,
          rings: rings,
          centerLat: centerLat,
          centerLng: centerLng,
          mainRadiusDeg: mainR,
          fullRadiusDeg: fullR,
          minLng: minLng,
          minLat: minLat,
          maxLng: maxLng,
          maxLat: maxLat,
        ),
      );
    }
    return GlobeData(regions);
  }

  final List<GlobeRegion> regions;
  final Map<String, GlobeRegion> byId;

  static const magic = 'LMG1';

  int get vertexCount => regions.fold(0, (n, r) => n + r.vertexCount);

  bool covers(Iterable<String> ids) => ids.every(byId.containsKey);

  /// The mainland centres averaged by size, plus the farthest mainland edge.
  ///
  /// By size, because a plain mean follows the count: Egypt's many small Delta
  /// governorates pulled the centre north and the bound grew to cover the south.
  static GlobeBounds? boundsOf(Iterable<GlobeRegion> regions) {
    final list = regions.toList();
    if (list.isEmpty) return null;
    var x = 0.0;
    var y = 0.0;
    var z = 0.0;
    for (final r in list) {
      final w = math.max(r.mainRadiusDeg * r.mainRadiusDeg, 1e-4);
      x += w * r.cx;
      y += w * r.cy;
      z += w * r.cz;
    }
    final n = math.sqrt(x * x + y * y + z * z);
    if (n < 1e-9) return const GlobeBounds(lat: 0, lng: 0, radiusDeg: 180);
    x /= n;
    y /= n;
    z /= n;
    var radius = 0.0;
    for (final r in list) {
      final d = (x * r.cx + y * r.cy + z * r.cz).clamp(-1.0, 1.0);
      radius = math.max(radius, math.acos(d) / _deg + r.mainRadiusDeg);
    }
    return GlobeBounds(lat: math.asin(z) / _deg, lng: math.atan2(y, x) / _deg, radiusDeg: radius);
  }
}

/// Meridians and parallels every 30°, as unit-vector polylines.
class GlobeGraticule {
  static final List<Float32List> lines = _build();

  static List<Float32List> _build() {
    final out = <Float32List>[];
    Float32List line(Iterable<(double, double)> pts) {
      final list = pts.toList();
      final v = Float32List(list.length * 3);
      for (var i = 0; i < list.length; i++) {
        final (lng, lat) = list[i];
        final c = math.cos(lat * _deg);
        v[i * 3] = c * math.cos(lng * _deg);
        v[i * 3 + 1] = c * math.sin(lng * _deg);
        v[i * 3 + 2] = math.sin(lat * _deg);
      }
      return v;
    }

    for (var lng = -180; lng < 180; lng += 30) {
      out.add(line([for (var lat = -85; lat <= 85; lat += 5) (lng.toDouble(), lat.toDouble())]));
    }
    for (var lat = -60; lat <= 60; lat += 30) {
      out.add(line([for (var lng = -180; lng <= 180; lng += 5) (lng.toDouble(), lat.toDouble())]));
    }
    return out;
  }
}
