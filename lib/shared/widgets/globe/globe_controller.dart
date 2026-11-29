import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'globe_projection.dart';

/// Runs the camera animations on behalf of a [GlobeController]; the view
/// attaches one so the controller owns no tickers.
abstract class GlobeAnimator {
  void flyTo(GlobeCamera target);
  void stop();

  /// A fly-to is under way: the camera is not where it will come to rest.
  bool get isFlying;
}

/// Owns the camera. Drags and pinches set it directly; fly-tos go through the
/// attached animator (or snap when there is none / motion is off).
class GlobeController extends ChangeNotifier {
  GlobeController({
    GlobeCamera camera = const GlobeCamera(lat: 20, lng: 20),
    double maxZoom = GlobeCamera.maxZoom,
  }) : this._(camera, _limit(maxZoom));

  GlobeController._(GlobeCamera camera, double maxZoom)
    : _maxZoom = maxZoom,
      _camera = camera.clamped(maxZoom: maxZoom);

  static double _limit(double maxZoom) =>
      maxZoom.clamp(GlobeCamera.minZoom, GlobeCamera.zoomCeiling);

  GlobeCamera _camera;
  double _maxZoom;
  GlobeAnimator? _animator;

  GlobeCamera get camera => _camera;

  /// How far in this camera may go: [GlobeCamera.maxZoom] for the world,
  /// [GlobeCamera.zoomLimitFor] its opening view for a framed map.
  double get maxZoom => _maxZoom;

  set maxZoom(double value) {
    final next = _limit(value);
    if (next == _maxZoom) return;
    _maxZoom = next;
    set(_camera);
  }

  bool get isFlying => _animator?.isFlying ?? false;

  void set(GlobeCamera camera) {
    final next = camera.clamped(maxZoom: _maxZoom);
    if (next == _camera) return;
    _camera = next;
    notifyListeners();
  }

  void rotateBy({double dLat = 0, double dLng = 0}) =>
      set(_camera.copyWith(lat: _camera.lat + dLat, lng: _camera.lng + dLng));

  /// Zooms; with a [focal] point and [viewport] the geography under the finger stays put.
  void zoomTo(double zoom, {Offset? focal, Size? viewport}) =>
      set(zoomedTo(zoom, focal: focal, viewport: viewport));

  /// The camera [zoomTo] would set, without setting it.
  GlobeCamera zoomedTo(double zoom, {Offset? focal, Size? viewport}) {
    var next = _camera.copyWith(zoom: zoom.clamp(GlobeCamera.minZoom, _maxZoom));
    if (focal == null || viewport == null) return next;
    final under = GlobeProjection(camera: _camera, size: viewport).unproject(focal);
    if (under == null) return next;
    // Each pass is a first-order drag; the second takes out most of what the first leaves.
    for (var pass = 0; pass < 2; pass++) {
      final after = GlobeProjection(camera: next, size: viewport);
      final (pos, depth) = after.projectLatLng(under.lat, under.lng);
      if (depth <= 0) break;
      final d = after.dragDelta(focal.dx - pos.dx, focal.dy - pos.dy);
      next = next.copyWith(lat: next.lat + d.dLat, lng: next.lng + d.dLng);
    }
    return next.clamped(maxZoom: _maxZoom);
  }

  void flyTo(GlobeCamera target, {required bool animate}) {
    final a = _animator;
    if (!animate || a == null) {
      a?.stop();
      set(target);
    } else {
      a.flyTo(target.clamped(maxZoom: _maxZoom));
    }
  }

  void stopAnimations() => _animator?.stop();

  void attach(GlobeAnimator animator) => _animator = animator;

  void detach(GlobeAnimator animator) {
    if (_animator == animator) _animator = null;
  }
}
