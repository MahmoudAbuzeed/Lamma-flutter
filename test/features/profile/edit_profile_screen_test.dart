import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/media/media_upload_exception.dart';
import 'package:lamma/features/media/data/media_repository.dart';
import 'package:lamma/features/profile/data/photo_picker.dart';
import 'package:lamma/features/profile/presentation/avatar_crop_screen.dart';
import 'package:lamma/features/profile/presentation/edit_profile_screen.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/recording_auth.dart';

/// Hands back [photo] (null: the player backed out) and says which source was asked for.
class _Picker extends PhotoPicker {
  _Picker(this.photo, {this.camera = false, this.denied = false});

  final Uint8List? photo;
  final bool camera;
  final bool denied;
  final List<String> asked = [];

  @override
  bool get cameraAvailable => camera;

  @override
  Future<Uint8List?> pick({required bool camera}) async {
    asked.add(camera ? 'camera' : 'library');
    if (denied) throw const PhotoAccessDenied();
    return photo;
  }
}

class _Media extends Mock implements MediaRepository {
  Exception? fail;
  final List<({Uint8List bytes, String mime, String kind})> uploads = [];

  @override
  Future<Map<String, dynamic>> upload({
    required Uint8List bytes,
    required String mime,
    required String kind,
    void Function(double)? onProgress,
    Duration timeout = const Duration(seconds: 90),
    Duration pollEvery = const Duration(milliseconds: 900),
  }) async {
    uploads.add((bytes: bytes, mime: mime, kind: kind));
    onProgress?.call(1);
    final f = fail;
    if (f != null) throw f;
    return {'id': 'm${uploads.length}', 'status': 'READY'};
  }
}

/// A [width] × [height] PNG: red on the left half, blue on the right.
Future<Uint8List> _photo(WidgetTester tester, {int width = 400, int height = 200}) async {
  final bytes = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..drawRect(
        Rect.fromLTWH(0, 0, width / 2, height.toDouble()),
        Paint()..color = const Color(0xFFFF0000),
      )
      ..drawRect(
        Rect.fromLTWH(width / 2, 0, width / 2, height.toDouble()),
        Paint()..color = const Color(0xFF0000FF),
      );
    final image = await recorder.endRecording().toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

/// Lets the engine finish decoding or encoding a picture, then shows the result.
Future<void> _engine(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
  await settle(tester);
}

Future<(RecordingAuth, _Picker, _Media, NavLog)> _pump(
  WidgetTester tester, {
  Uint8List? photo,
  bool camera = false,
  bool denied = false,
  Locale locale = en,
}) async {
  final auth = RecordingAuth(memberAuth());
  final picker = _Picker(photo, camera: camera, denied: denied);
  final media = _Media();
  final nav = await pumpScreen(
    tester,
    const EditProfileScreen(),
    authController: () => auth,
    locale: locale,
    overrides: [
      photoPickerProvider.overrideWithValue(picker),
      mediaRepositoryProvider.overrideWithValue(media),
    ],
  );
  return (auth, picker, media, nav);
}

Future<void> _choose(WidgetTester tester, String row) async {
  await tester.tap(find.byType(TextButton).first);
  await settle(tester);
  await tester.tap(find.text(row));
  await settle(tester);
}

/// Library → frame it → use it.
Future<void> _setPhoto(WidgetTester tester) async {
  await _choose(tester, 'Choose from library');
  await _engine(tester);
  await tester.tap(find.widgetWithText(LammaButton, 'Use photo'));
  await _engine(tester);
}

void main() {
  testWidgets('without a photo it offers to add one, from the library only on a simulator', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('Add a photo'), findsOneWidget);
    await tester.tap(find.text('Add a photo'));
    await settle(tester);
    expect(find.text('Choose from library'), findsOneWidget);
    expect(find.text('Take a photo'), findsNothing);
    expect(find.text('Remove photo'), findsNothing);
  });

  testWidgets('with a camera, taking a photo is offered and asks the camera', (tester) async {
    final (_, picker, _, _) = await _pump(tester, camera: true);
    await _choose(tester, 'Take a photo');
    expect(picker.asked, ['camera']);
  });

  testWidgets('a camera the player has switched off for the app says where to allow it', (
    tester,
  ) async {
    final (auth, _, media, _) = await _pump(tester, camera: true, denied: true);
    await _choose(tester, 'Take a photo');
    expect(
      find.text('Lamma has no access to your camera or photos. Allow it in Settings.'),
      findsOneWidget,
    );
    expect(media.uploads, isEmpty);
    expect(auth.patches, isEmpty);
  });

  testWidgets('a chosen photo is framed, uploaded as a square PNG and set on the profile', (
    tester,
  ) async {
    final (auth, picker, media, nav) = await _pump(tester, photo: await _photo(tester));
    await _choose(tester, 'Choose from library');
    expect(picker.asked, ['library']);
    await _engine(tester);
    expect(find.byType(AvatarCropScreen), findsOneWidget);
    expect(find.text('Position your photo'), findsOneWidget);
    expect(find.text('Drag and pinch to fit the circle.'), findsOneWidget);

    await tester.tap(find.widgetWithText(LammaButton, 'Use photo'));
    await _engine(tester);

    expect(find.byType(AvatarCropScreen), findsNothing);
    final upload = media.uploads.single;
    expect((upload.mime, upload.kind), ('image/png', 'IMAGE'));
    final sent = await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(upload.bytes);
      return (await codec.getNextFrame()).image;
    });
    expect((sent!.width, sent.height), (avatarUploadSize, avatarUploadSize));
    // The photo applied at once, apart from Save: the screen is still open.
    expect(auth.patches, [
      {'avatarMediaId': 'm1'},
    ]);
    expect(nav, isEmpty);
    expect(find.text('Photo updated'), findsOneWidget);
    expect(find.text('Change photo'), findsOneWidget);
  });

  testWidgets('with a photo, it can be removed', (tester) async {
    final (auth, _, _, _) = await _pump(tester, photo: await _photo(tester));
    await _setPhoto(tester);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    await _choose(tester, 'Remove photo');
    expect(auth.patches.last, {'avatarMediaId': null});
    expect(find.text('Photo removed'), findsOneWidget);
    expect(find.text('Add a photo'), findsOneWidget);
  });

  testWidgets('a picture moderation refuses is said plainly and the profile is untouched', (
    tester,
  ) async {
    final (auth, _, media, _) = await _pump(tester, photo: await _photo(tester));
    media.fail = const MediaUploadException(MediaUploadFailure.rejected, 'gore');
    await _setPhoto(tester);
    expect(find.text("This picture can't be used. Try another one."), findsOneWidget);
    expect(auth.patches, isEmpty);
    expect(find.text('Add a photo'), findsOneWidget);
  });

  testWidgets('backing out of the library or of the framing changes nothing', (tester) async {
    final (auth, _, media, _) = await _pump(tester);
    await _choose(tester, 'Choose from library');
    expect(find.byType(AvatarCropScreen), findsNothing);

    final (auth2, _, media2, _) = await _pump(tester, photo: await _photo(tester));
    await _choose(tester, 'Choose from library');
    await _engine(tester);
    await tester.tap(find.byType(LammaBackButton));
    await settle(tester);
    expect(find.byType(AvatarCropScreen), findsNothing);
    for (final (a, m) in [(auth, media), (auth2, media2)]) {
      expect(m.uploads, isEmpty);
      expect(a.patches, isEmpty);
    }
  });

  testWidgets('a file that is not a picture says so and cannot be used', (tester) async {
    final (_, _, media, _) = await _pump(tester, photo: Uint8List.fromList([1, 2, 3, 4]));
    await _choose(tester, 'Choose from library');
    await _engine(tester);
    expect(find.text("This picture couldn't be opened."), findsOneWidget);
    expect(
      tester.widget<LammaButton>(find.widgetWithText(LammaButton, 'Use photo')).onPressed,
      isNull,
    );
    expect(media.uploads, isEmpty);
  });

  testWidgets('Save still sends only the fields that changed, and closes', (tester) async {
    final (auth, _, _, _) = await _pump(tester);
    await tester.enterText(
      find.descendant(
        of: find.widgetWithText(LammaTextField, 'Your name'),
        matching: find.byType(EditableText),
      ),
      'Mona A.',
    );
    await tester.tap(find.widgetWithText(LammaButton, 'Save'));
    await settle(tester);
    expect(auth.patches, [
      {'name': 'Mona A.'},
    ]);
  });

  group('framing', () {
    Future<ui.Image> framed(WidgetTester tester, {Offset? drag}) async {
      final (_, _, media, _) = await _pump(tester, photo: await _photo(tester));
      await _choose(tester, 'Choose from library');
      await _engine(tester);
      if (drag != null) {
        await tester.drag(find.byType(InteractiveViewer), drag);
        await settle(tester);
      }
      await tester.tap(find.widgetWithText(LammaButton, 'Use photo'));
      await _engine(tester);
      final image = await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(media.uploads.single.bytes);
        return (await codec.getNextFrame()).image;
      });
      return image!;
    }

    /// 'red' or 'blue' at a point of the uploaded square.
    Future<String> colourAt(WidgetTester tester, ui.Image image, int x, int y) async {
      final data = await tester.runAsync(() => image.toByteData());
      final i = (y * image.width + x) * 4;
      final (r, b) = (data!.getUint8(i), data.getUint8(i + 2));
      return r > b ? 'red' : 'blue';
    }

    testWidgets('a see-through picture goes up on a solid ground', (tester) async {
      final clear = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder);
        final image = await recorder.endRecording().toImage(200, 200);
        return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      });
      final (_, _, media, _) = await _pump(tester, photo: clear);
      await _setPhoto(tester);
      final data = await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(media.uploads.single.bytes);
        return await (await codec.getNextFrame()).image.toByteData();
      });
      // Alpha of the first and of a middle pixel: fully opaque.
      expect(data!.getUint8(3), 255);
      expect(data.getUint8((256 * 512 + 256) * 4 + 3), 255);
    });

    testWidgets('untouched, the middle of the photo is what goes up', (tester) async {
      final image = await framed(tester);
      expect(await colourAt(tester, image, 20, 256), 'red');
      expect(await colourAt(tester, image, 490, 256), 'blue');
    });

    testWidgets('dragging the photo right brings its left side into the frame', (tester) async {
      final image = await framed(tester, drag: const Offset(600, 0));
      expect(await colourAt(tester, image, 20, 256), 'red');
      expect(await colourAt(tester, image, 490, 256), 'red');
    });

    testWidgets('dragging it left brings its right side into the frame', (tester) async {
      final image = await framed(tester, drag: const Offset(-600, 0));
      expect(await colourAt(tester, image, 20, 256), 'blue');
      expect(await colourAt(tester, image, 490, 256), 'blue');
    });
  });

  for (final locale in [arEG, en]) {
    testWidgets('the framing screen fits a short phone (${locale.languageCode})', (tester) async {
      await _pump(tester, photo: await _photo(tester, width: 300, height: 900), locale: locale);
      tester.view.physicalSize = const Size(360 * 3, 640 * 3);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await settle(tester);
      await tester.tap(find.byType(TextButton).first);
      await settle(tester);
      await tester.tap(find.byType(ListTile).first);
      await settle(tester);
      await _engine(tester);
      expect(find.byType(AvatarCropScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
