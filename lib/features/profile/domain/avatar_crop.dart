import 'dart:math' as math;

/// A square of the source image, in image pixels.
typedef CropSquare = ({double left, double top, double side});

/// How far the picture can be zoomed past filling the frame.
const double avatarMaxZoom = 4;

/// The scale at which the image's shorter side exactly fills a square frame
/// [viewport] wide, so the frame is always covered.
double avatarCoverScale({
  required double imageWidth,
  required double imageHeight,
  required double viewport,
}) => viewport / math.min(imageWidth, imageHeight);

/// Where the image sits before the player touches it: centred in the frame.
({double dx, double dy}) avatarCropStart({
  required double imageWidth,
  required double imageHeight,
  required double viewport,
}) {
  final cover = avatarCoverScale(
    imageWidth: imageWidth,
    imageHeight: imageHeight,
    viewport: viewport,
  );
  return (dx: -(imageWidth * cover - viewport) / 2, dy: -(imageHeight * cover - viewport) / 2);
}

/// The part of the image showing through the frame.
///
/// The image is laid out at its cover scale, then moved by ([dx], [dy]) and
/// magnified by [zoom] about the frame's top-left corner, which is how a pan
/// and pinch viewer reports its state. The answer is kept inside the image
/// whatever the inputs, so a frame dragged past an edge still crops pixels
/// that exist.
CropSquare avatarCropSquare({
  required double imageWidth,
  required double imageHeight,
  required double viewport,
  required double zoom,
  required double dx,
  required double dy,
}) {
  final shorter = math.min(imageWidth, imageHeight);
  final cover = viewport / shorter;
  final z = zoom.clamp(1.0, avatarMaxZoom);
  final side = shorter / z;
  final left = (-dx / (z * cover)).clamp(0.0, imageWidth - side);
  final top = (-dy / (z * cover)).clamp(0.0, imageHeight - side);
  return (left: left, top: top, side: side);
}
