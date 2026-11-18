import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'globe_projection.dart';

/// Runs the camera animations on behalf of a [GlobeController]; the view
/// attaches one so the controller owns no tickers.
abstract class GlobeAnimator {
  void flyTo(GlobeCamera target);
  void stop();
}

/// Owns the camera. Drags and pinches set it directly; fly-tos go through the
/// attached animator (or snap when there is none / motion is off).
class GlobeController extends ChangeNotifier {
  GlobeController({GlobeCamera camera = const GlobeCamera(lat: 20, lng: 20)})
    : _camera = camera.clamped();

  GlobeCamera _camera;
  GlobeAnimator? _animator;

  GlobeCamera get camera => _camera;

  void set(GlobeCamera camera) {
    final next = camera.clamped();
    if (next == _camera) return;
    _camera = next;
    notifyListeners();
  }

  void rotateBy({double dLat = 0, double dLng = 0}) =>
      set(_camera.copyWith(lat: _camera.lat + dLat, lng: _camera.lng + dLng));

  /// Zooms; with a [focal] point and [viewport] the geography under the finger stays put.
  void zoomTo(double zoom, {Offset? focal, Size? viewport}) {
    var next = _camera.copyWith(zoom: zoom.clamp(GlobeCamera.minZoom, GlobeCamera.maxZoom));
    if (focal != null && viewport != null) {
      final under = GlobeProjection(camera: _camera, size: viewport).unproject(focal);
      if (under != null) {
        final after = GlobeProjection(camera: next, size: viewport);
        final (pos, depth) = after.projectLatLng(under.lat, under.lng);
        if (depth > 0) {
          final d = after.dragDelta(focal.dx - pos.dx, focal.dy - pos.dy);
          next = next.copyWith(lat: next.lat + d.dLat, lng: next.lng + d.dLng);
        }
      }
    }
    set(next);
  }

  void flyTo(GlobeCamera target, {required bool animate}) {
    final a = _animator;
    if (!animate || a == null) {
      a?.stop();
      set(target);
    } else {
      a.flyTo(target.clamped());
    }
  }

  void stopAnimations() => _animator?.stop();

  void attach(GlobeAnimator animator) => _animator = animator;

  void detach(GlobeAnimator animator) {
    if (_animator == animator) _animator = null;
  }
}
