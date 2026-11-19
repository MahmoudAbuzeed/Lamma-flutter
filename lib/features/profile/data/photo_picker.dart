import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'photo_picker.g.dart';

/// The player has refused the app the camera or the photo library.
class PhotoAccessDenied implements Exception {
  const PhotoAccessDenied();
}

/// Where a profile photo comes from: the library or the camera.
class PhotoPicker {
  final _picker = ImagePicker();

  /// False on a simulator and on devices without a camera.
  bool get cameraAvailable => _picker.supportsImageSource(ImageSource.camera);

  /// The chosen photo's bytes, or null when the player backs out. The photo
  /// is scaled down on the way in: an avatar never needs the full sensor.
  /// Throws [PhotoAccessDenied] when the system setting forbids the source.
  Future<Uint8List?> pick({required bool camera}) async {
    try {
      final picked = await _picker.pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 92,
      );
      return await picked?.readAsBytes();
    } on PlatformException catch (e) {
      // The codes image_picker reports for a refused permission.
      if (e.code == 'camera_access_denied' || e.code == 'photo_access_denied') {
        throw const PhotoAccessDenied();
      }
      rethrow;
    }
  }
}

@Riverpod(keepAlive: true)
PhotoPicker photoPicker(Ref ref) => PhotoPicker();
