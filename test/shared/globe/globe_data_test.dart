import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/shared/widgets/globe/globe.dart';

GlobeData loadGlobe(String slug) =>
    GlobeData.decode(File('assets/maps/globe/$slug.bin').readAsBytesSync().buffer.asByteData());

Set<String> svgIds(String slug) =>
    RegExp('id="([^"]+)"')
        .allMatches(File('assets/maps/$slug.svg').readAsStringSync())
        .map((m) => m.group(1)!)
        .toSet();

void main() {
  group('bundled globe data', () {
    test('the world covers every SVG country plus the small states, within budget', () {
      final world = loadGlobe('world');
      expect(world.vertexCount, lessThanOrEqualTo(12000));
      expect(world.regions.every((r) => r.rings.isNotEmpty), isTrue);
      expect(world.byId.keys.toSet().containsAll(svgIds('world')), isTrue);
      for (final id in ['EG', 'SA', 'BH', 'SG', 'MT', 'KM', 'PS', 'AQ']) {
        expect(world.byId, contains(id));
      }
    });

    test('the overlays match their SVG ids exactly', () {
      for (final slug in ['egypt-governorates', 'saudi-regions']) {
        final data = loadGlobe(slug);
        expect(data.vertexCount, lessThanOrEqualTo(3000), reason: slug);
        expect(data.byId.keys.toSet(), svgIds(slug), reason: slug);
      }
      expect(loadGlobe('egypt-governorates').byId, contains('EG-LX'));
    });

    test('Cairo is in Egypt, the open Mediterranean is nowhere', () {
      final world = loadGlobe('world');
      expect(world.byId['EG']!.contains(31.2357, 30.0444), isTrue);
      expect(world.byId['SA']!.contains(31.2357, 30.0444), isFalse);
      expect(
        GlobeHit.regionAt(base: world, tappable: const ['EG', 'SA', 'TN'], lat: 35.5, lng: 20),
        isNull,
      );
      expect(
        GlobeHit.regionAt(base: world, tappable: const ['EG', 'SA', 'TN'], lat: 30, lng: 31),
        'EG',
      );
    });

    test('the halo finds Bahrain from the sea next to it', () {
      final world = loadGlobe('world');
      const tappable = ['BH', 'SA', 'QA'];
      expect(GlobeHit.regionAt(base: world, tappable: tappable, lat: 26.1, lng: 50.72), isNull);
      expect(
        GlobeHit.regionAt(base: world, tappable: tappable, lat: 26.1, lng: 50.72, haloDeg: 0.5),
        'BH',
      );
    });

    test(
      'anyRegion reports land outside the tappable set; the halo still reaches from the sea',
      () {
        final world = loadGlobe('world');
        const tappable = ['EG', 'SA', 'TN'];
        expect(GlobeHit.regionAt(base: world, tappable: tappable, lat: 27, lng: 18), isNull);
        expect(
          GlobeHit.regionAt(base: world, tappable: tappable, lat: 27, lng: 18, anyRegion: true),
          'LY',
        );
        expect(
          GlobeHit.regionAt(
            base: world,
            tappable: const ['BH'],
            lat: 26.1,
            lng: 50.72,
            haloDeg: 0.5,
            anyRegion: true,
          ),
          'BH',
        );
        // A tap inside Saudi Arabia next to Bahrain is Saudi Arabia, not a halo hit on Bahrain.
        expect(
          GlobeHit.regionAt(
            base: world,
            tappable: const ['BH'],
            lat: 26.0,
            lng: 49.95,
            haloDeg: 0.5,
            anyRegion: true,
          ),
          'SA',
        );
      },
    );

    test('the overlay wins over the base for the same id', () {
      final world = loadGlobe('world');
      final egypt = loadGlobe('egypt-governorates');
      expect(
        GlobeHit.regionAt(
          base: world,
          overlay: egypt,
          tappable: const ['EG-C', 'EG-ALX'],
          lat: 30.07,
          lng: 31.33,
        ),
        'EG-C',
      );
    });

    test('bounds of Egypt sit on Egypt', () {
      final world = loadGlobe('world');
      final b = GlobeData.boundsOf([world.byId['EG']!])!;
      expect(b.lat, closeTo(26.8, 2));
      expect(b.lng, closeTo(30.5, 2));
      expect(b.radiusDeg, inInclusiveRange(4, 10));
      expect(world.covers(const ['EG', 'SA']), isTrue);
      expect(world.covers(const ['EG', 'ZZ']), isFalse);
    });

    test('the governorates quiz may zoom in past ×20', () {
      final egypt = loadGlobe('egypt-governorates');
      final opening = GlobeCamera.framing(GlobeData.boundsOf(egypt.regions)!);
      expect(opening.zoom, inInclusiveRange(4.5, 6.5));
      expect(GlobeCamera.zoomLimitFor(opening.zoom), greaterThanOrEqualTo(20));
    });

    test('culling never drops a ring that reaches the screen', () {
      final world = loadGlobe('world');
      final egypt = loadGlobe('egypt-governorates');
      const size = Size(393, 420);
      final screen = Offset.zero & size;
      final probes = [
        for (final fx in [0.02, 0.5, 0.98])
          for (final fy in [0.02, 0.5, 0.98]) Offset(size.width * fx, size.height * fy),
      ];
      final cameras = [
        for (final zoom in [1.0, 3.0, 8.0, 24.0, 40.0])
          for (final (lat, lng) in [
            (26.8, 30.8),
            (31.2, 32.3),
            (0.0, 0.0),
            (60.0, -150.0),
            (62.0, 95.0),
            (-25.0, 134.0),
          ])
            GlobeCamera(lat: lat, lng: lng, zoom: zoom),
      ];
      for (final camera in cameras) {
        final p = GlobeProjection(camera: camera, size: size);
        final under = [for (final at in probes) ?p.unproject(at)];
        for (final region in [...world.regions, ...egypt.regions]) {
          for (final ring in region.rings) {
            var reaches = false;
            final v = ring.xyz;
            for (var i = 0; i < v.length && !reaches; i += 3) {
              if (p.depth(v[i], v[i + 1], v[i + 2]) <= 0) continue;
              reaches = screen.contains(p.project(v[i], v[i + 1], v[i + 2]));
            }
            // A ring around the whole viewport has no vertex on it but fills it.
            reaches = reaches || under.any((ll) => !ring.isHole && ring.contains(ll.lng, ll.lat));
            if (!reaches) continue;
            final why = '${region.id} at $camera';
            expect(p.mayShow(region), isTrue, reason: why);
            expect(p.mayShowRing(ring), isTrue, reason: why);
          }
        }
      }
    });

    test('zoomed in on Cairo, most of the world is culled', () {
      final world = loadGlobe('world');
      const size = Size(393, 420);
      int drawn(double zoom) {
        final p = GlobeProjection(
          camera: GlobeCamera(lat: 30.04, lng: 31.24, zoom: zoom),
          size: size,
        );
        var n = 0;
        for (final region in world.regions.where(p.mayShow)) {
          for (final ring in region.rings.where(p.mayShowRing)) {
            n += ring.length;
          }
        }
        return n;
      }

      expect(drawn(24), lessThan(drawn(1) ~/ 10));
      expect(drawn(24), greaterThan(0));
    });
  });

  test('decode round-trips a hand-encoded square', () {
    final b = BytesBuilder()
      ..add('LMG1'.codeUnits)
      ..add(_u16(1))
      ..add(_f32([0, 0, 10, 10]))
      ..add([2])
      ..add('XX'.codeUnits)
      ..add(_f32([5, 5, 7, 7, 0, 0, 10, 10]))
      ..add(_u16(1))
      ..add([0])
      ..add(_u16(4))
      ..add(_i16([0, 0, 1000, 0, 1000, 1000, 0, 1000]));
    final data = GlobeData.decode(b.toBytes().buffer.asByteData());
    final r = data.byId['XX']!;
    expect(r.rings.single.length, 4);
    expect(r.centerLat, 5);
    expect(r.mainRadiusDeg, 7);
    expect(r.contains(5, 5), isTrue);
    expect(r.contains(20, 20), isFalse);
    expect(r.distanceDeg(r.cx, r.cy, r.cz), closeTo(7.07, 0.1));
    expect(() => GlobeData.decode(ByteData(2)), throwsFormatException);
  });
}

Uint8List _u16(int v) => Uint8List(2)..buffer.asByteData().setUint16(0, v, Endian.little);

Uint8List _f32(List<double> values) {
  final out = Uint8List(values.length * 4);
  final d = out.buffer.asByteData();
  for (var i = 0; i < values.length; i++) {
    d.setFloat32(i * 4, values[i], Endian.little);
  }
  return out;
}

Uint8List _i16(List<int> values) {
  final out = Uint8List(values.length * 2);
  final d = out.buffer.asByteData();
  for (var i = 0; i < values.length; i++) {
    d.setInt16(i * 2, values[i], Endian.little);
  }
  return out;
}
