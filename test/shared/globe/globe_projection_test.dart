import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/shared/widgets/globe/globe.dart';

void main() {
  const cairoLat = 30.0444;
  const cairoLng = 31.2357;
  const size = Size(400, 400);
  const cairoCam = GlobeCamera(lat: cairoLat, lng: cairoLng);

  group('GlobeProjection', () {
    test('the camera centre projects to the disc centre, fully facing', () {
      final p = GlobeProjection(camera: cairoCam, size: size);
      final (pos, depth) = p.projectLatLng(cairoLat, cairoLng);
      expect(pos.dx, closeTo(200, 1e-6));
      expect(pos.dy, closeTo(200, 1e-6));
      expect(depth, closeTo(1, 1e-9));
      expect(p.radius, closeTo(188, 1e-9));
    });

    test('the antipode faces away', () {
      final p = GlobeProjection(camera: cairoCam, size: size);
      final (_, depth) = p.projectLatLng(-cairoLat, cairoLng + 180);
      expect(depth, closeTo(-1, 1e-9));
    });

    test('north is up and east is right', () {
      final p = GlobeProjection(camera: const GlobeCamera(lat: 0, lng: 0), size: size);
      final (north, _) = p.projectLatLng(60, 0);
      expect(north.dx, closeTo(200, 1e-6));
      expect(north.dy, lessThan(200));
      final (east, _) = p.projectLatLng(0, 60);
      expect(east.dy, closeTo(200, 1e-6));
      expect(east.dx, greaterThan(200));
      final (pole, depth) = p.projectLatLng(90, 0);
      expect(pole.dy, closeTo(200 - p.radius, 1e-6));
      expect(depth, closeTo(0, 1e-9));
    });

    test('unproject inverts project across the visible hemisphere', () {
      final p = GlobeProjection(camera: const GlobeCamera(lat: 25, lng: 40, zoom: 2), size: size);
      for (var lat = -80.0; lat <= 80; lat += 20) {
        for (var lng = -180.0; lng < 180; lng += 30) {
          final (pos, depth) = p.projectLatLng(lat, lng);
          if (depth < 0.05) continue;
          final back = p.unproject(pos)!;
          expect(back.lat, closeTo(lat, 1e-6), reason: '$lat,$lng');
          expect(GlobeCamera.wrapLng(back.lng - lng), closeTo(0, 1e-6), reason: '$lat,$lng');
        }
      }
    });

    test('points off the disc unproject to null', () {
      final p = GlobeProjection(camera: cairoCam, size: size);
      expect(p.unproject(Offset.zero), isNull);
      expect(p.unproject(const Offset(200, 200)), isNotNull);
    });

    test('a drag to the right turns the globe west, a drag down tilts north', () {
      final p = GlobeProjection(camera: cairoCam, size: size);
      expect(p.dragDelta(10, 0).dLng, lessThan(0));
      expect(p.dragDelta(0, 10).dLat, greaterThan(0));
      expect(p.dragDelta(10, 0).dLat, 0);
    });

    test('rings facing away are skipped, facing rings land inside the disc', () {
      final p = GlobeProjection(camera: cairoCam, size: size);
      Float32List ring(double lat, double lng) {
        final pts = [
          (lat - 2, lng - 2),
          (lat - 2, lng + 2),
          (lat + 2, lng + 2),
          (lat + 2, lng - 2),
        ];
        return GlobeRing(
          lngLat: Float32List.fromList([
            for (final (la, ln) in pts) ...[ln, la],
          ]),
          isHole: false,
        ).xyz;
      }

      expect(p.appendRing(Path(), ring(-cairoLat, cairoLng + 180)), isFalse);
      final path = Path();
      final b = [double.infinity, double.infinity, -double.infinity, -double.infinity];
      expect(p.appendRing(path, ring(cairoLat, cairoLng), b), isTrue);
      expect(b[0], greaterThan(200 - p.radius));
      expect(b[2], lessThan(200 + p.radius));
      expect(path.getBounds().contains(const Offset(200, 200)), isTrue);
    });
  });

  group('GlobeCamera', () {
    test('clamps pitch and zoom, wraps longitude', () {
      final c = const GlobeCamera(lat: 95, lng: 181, zoom: 20).clamped();
      expect(c.lat, GlobeCamera.maxLat);
      expect(c.lng, closeTo(-179, 1e-9));
      expect(c.zoom, GlobeCamera.maxZoom);
      expect(GlobeCamera.wrapLng(-190), closeTo(170, 1e-9));
    });

    test('framing zooms in on a small extent and out for a hemisphere', () {
      final egypt = GlobeCamera.framing(const GlobeBounds(lat: 26.8, lng: 30.8, radiusDeg: 6));
      expect(egypt.lat, closeTo(26.8, 1e-9));
      expect(egypt.zoom, inInclusiveRange(4, 6.5));
      final wide = GlobeCamera.framing(const GlobeBounds(lat: 20, lng: 20, radiusDeg: 90));
      expect(wide.zoom, GlobeCamera.minZoom);
    });

    test('framing a tiny extent is not held to the world view limit', () {
      final tiny = GlobeCamera.framing(const GlobeBounds(lat: 26, lng: 50.5, radiusDeg: 1));
      expect(tiny.zoom, greaterThan(GlobeCamera.maxZoom));
      expect(tiny.zoom, lessThanOrEqualTo(GlobeCamera.zoomCeiling));
    });

    test('a framed map may zoom eight times past its opening view', () {
      final egyptLike = GlobeCamera.framing(
        const GlobeBounds(lat: 26.8, lng: 30.8, radiusDeg: 5.7),
      );
      expect(GlobeCamera.zoomLimitFor(egyptLike.zoom), greaterThanOrEqualTo(20));
      // The governorates quiz opens around ×3 (its bounds reach Sinai and the far south).
      expect(GlobeCamera.zoomLimitFor(3.03), closeTo(24.24, 1e-9));
      expect(GlobeCamera.zoomLimitFor(1), GlobeCamera.maxZoom);
      expect(GlobeCamera.zoomLimitFor(30), GlobeCamera.zoomCeiling);
    });
  });

  group('GlobeProjection far in', () {
    const phone = Size(393, 420);

    test('the disc fills the viewport only when zoomed far in', () {
      expect(GlobeProjection(camera: cairoCam, size: phone).fillsViewport, isFalse);
      final near = GlobeProjection(camera: cairoCam.copyWith(zoom: 24), size: phone);
      expect(near.fillsViewport, isTrue);
    });

    test('a point and its neighbour 0.01° away stay apart, and unproject still inverts', () {
      final p = GlobeProjection(camera: cairoCam.copyWith(zoom: 30), size: phone);
      final (a, _) = p.projectLatLng(cairoLat, cairoLng);
      final (b, _) = p.projectLatLng(cairoLat, cairoLng + 0.01);
      expect((b - a).distance, greaterThan(0.5));
      final back = p.unproject(const Offset(120, 300))!;
      final (pos, depth) = p.projectLatLng(back.lat, back.lng);
      expect(depth, greaterThan(0));
      expect((pos - const Offset(120, 300)).distance, lessThan(1e-6));
    });
  });

  group('GlobeController', () {
    test('set clamps and notifies once per change', () {
      final c = GlobeController();
      var n = 0;
      c.addListener(() => n++);
      c.set(const GlobeCamera(lat: 100, lng: 0, zoom: 1));
      expect(c.camera.lat, GlobeCamera.maxLat);
      expect(n, 1);
      c.set(c.camera);
      expect(n, 1);
    });

    test('flyTo snaps when nothing animates it', () {
      final c = GlobeController()..flyTo(cairoCam, animate: true);
      expect(c.camera, cairoCam);
    });

    test('zoomTo keeps the geography under the focal point', () {
      final c = GlobeController(camera: cairoCam);
      const focal = Offset(260, 170);
      final under = GlobeProjection(camera: c.camera, size: size).unproject(focal)!;
      c.zoomTo(2, focal: focal, viewport: size);
      expect(c.camera.zoom, 2);
      final (pos, _) = GlobeProjection(
        camera: c.camera,
        size: size,
      ).projectLatLng(under.lat, under.lng);
      // The correction is a first-order drag; without it the point would sit ~80 px away.
      expect((pos - focal).distance, lessThan(12));
    });

    test('the world camera stops at the world limit', () {
      final c = GlobeController(camera: cairoCam)..zoomTo(30);
      expect(c.camera.zoom, GlobeCamera.maxZoom);
    });

    test('every way in honours the instance limit', () {
      final c = GlobeController(camera: cairoCam, maxZoom: 24);
      c.zoomTo(30, focal: const Offset(260, 170), viewport: size);
      expect(c.camera.zoom, 24);
      c.set(cairoCam.copyWith(zoom: 50));
      expect(c.camera.zoom, 24);
      c.flyTo(cairoCam.copyWith(zoom: 50), animate: true);
      expect(c.camera.zoom, 24);
      expect(c.zoomedTo(100).zoom, 24);
      c.zoomTo(12);
      expect(c.camera.zoom, 12);
    });

    test('the limit never passes the ceiling', () {
      expect(GlobeController(maxZoom: 500).maxZoom, GlobeCamera.zoomCeiling);
    });

    test('lowering the limit pulls the camera back and notifies', () {
      final c = GlobeController(camera: cairoCam.copyWith(zoom: 20), maxZoom: 24);
      var n = 0;
      c.addListener(() => n++);
      expect(c.camera.zoom, 20);
      c.maxZoom = 8;
      expect(c.camera.zoom, 8);
      expect(n, 1);
      c.maxZoom = 8;
      expect(n, 1);
    });

    test('zooming far in keeps the geography under the finger', () {
      final c = GlobeController(camera: cairoCam.copyWith(zoom: 10), maxZoom: 24);
      const focal = Offset(300, 120);
      final under = GlobeProjection(camera: c.camera, size: size).unproject(focal)!;
      c.zoomTo(20, focal: focal, viewport: size);
      final (pos, _) = GlobeProjection(
        camera: c.camera,
        size: size,
      ).projectLatLng(under.lat, under.lng);
      expect((pos - focal).distance, lessThan(2));
    });
  });
}
