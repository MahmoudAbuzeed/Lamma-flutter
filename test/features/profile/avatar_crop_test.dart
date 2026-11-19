import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/profile/domain/avatar_crop.dart';

void main() {
  const frame = 300.0;

  CropSquare crop(double w, double h, {double zoom = 1, double? dx, double? dy}) {
    final start = avatarCropStart(imageWidth: w, imageHeight: h, viewport: frame);
    return avatarCropSquare(
      imageWidth: w,
      imageHeight: h,
      viewport: frame,
      zoom: zoom,
      dx: dx ?? start.dx,
      dy: dy ?? start.dy,
    );
  }

  test('the shorter side fills the frame', () {
    expect(avatarCoverScale(imageWidth: 1200, imageHeight: 600, viewport: frame), 0.5);
    expect(avatarCoverScale(imageWidth: 600, imageHeight: 1200, viewport: frame), 0.5);
    expect(avatarCoverScale(imageWidth: 150, imageHeight: 150, viewport: frame), 2);
  });

  test('untouched, a landscape photo gives its centre square', () {
    expect(crop(1200, 600), (left: 300.0, top: 0.0, side: 600.0));
  });

  test('untouched, a portrait photo gives its centre square', () {
    expect(crop(600, 1200), (left: 0.0, top: 300.0, side: 600.0));
  });

  test('a square photo is taken whole', () {
    expect(crop(800, 800), (left: 0.0, top: 0.0, side: 800.0));
  });

  test('dragging the picture right shows what was on its left', () {
    // Translation 0 puts the image's left edge on the frame's left edge.
    expect(crop(1200, 600, dx: 0).left, 0);
    // Fully the other way: the right edge on the frame's right edge.
    expect(crop(1200, 600, dx: -300).left, 600);
  });

  test('zooming in shrinks the square around the frame corner it reports', () {
    // 2× about the top-left corner of a centred landscape photo.
    final c = crop(1200, 600, zoom: 2, dx: -600, dy: -150);
    expect(c.side, 300);
    expect(c.left, 600);
    expect(c.top, 150);
  });

  test('the square stays inside the image whatever the gesture reports', () {
    for (final (zoom, dx, dy) in [
      (1.0, 500.0, 500.0),
      (1.0, -5000.0, -5000.0),
      (4.0, 9000.0, -9000.0),
      (0.2, 0.0, 0.0),
      (40.0, -100.0, -100.0),
    ]) {
      final c = crop(1200, 600, zoom: zoom, dx: dx, dy: dy);
      expect(c.side, inInclusiveRange(600 / avatarMaxZoom, 600), reason: '$zoom');
      expect(c.left, inInclusiveRange(0, 1200 - c.side), reason: '$zoom $dx');
      expect(c.top, inInclusiveRange(0, 600 - c.side), reason: '$zoom $dy');
    }
  });
}
