// Store renders run through `flutter test` but live outside test/, so the analyzer
// treats them as app code.
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test/helpers/pump_screen.dart';

/// A screen size the stores ask for, in logical points, with the safe area a real
/// device of that size reserves (status bar, home indicator).
class Device {
  const Device(this.name, this.size, this.ratio, {this.top = 0, this.bottom = 0});

  final String name;
  final Size size;
  final double ratio;
  final double top;
  final double bottom;

  /// iPhone 17 Pro: 1206 × 2622, the size App Store Connect requires.
  static const iphone = Device('iphone', Size(402, 874), 3, top: 62, bottom: 34);

  /// The foldable iPhone, folded (outer display): 1398 × 2034.
  static const duoOuter = Device('duo_outer', Size(466, 678), 3, top: 44, bottom: 20);

  /// The foldable iPhone, open (inner display): 2007 × 2853.
  static const duoInner = Device('duo_inner', Size(669, 951), 3, top: 44, bottom: 20);

  /// iPad Pro 13-inch: 2064 × 2752.
  static const ipad = Device('ipad', Size(1032, 1376), 2, top: 24, bottom: 20);
}

const arEG = Locale('ar', 'EG');

/// No sounds: the test runner has no audio plugin.
class SilentSfx extends Fake implements SfxService {
  @override
  Future<void> warmUp() async {}

  @override
  Future<void> reclaimSession() async {}

  @override
  Future<void> play(Sfx sfx, {double volume = 1, double rate = 1}) async {}

  @override
  void dispose() {}
}

/// Loads every font the app bundles, the packaged icon fonts included, so text is drawn with
/// the real glyphs instead of the test font.
Future<void> loadAppFonts() async {
  final manifest = json.decode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in (entry['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

/// Pumps [screen] on [device] the way the app shows it: the app's theme, Arabic, the
/// background, a real router whose other routes are stubs. Network-backed providers must
/// be overridden by the caller.
Future<void> pumpStoreScreen(
  WidgetTester tester,
  Widget screen, {
  required Device device,
  List<dynamic> overrides = const [],
  Map<String, Object> prefs = const {},
  LammaLook look = LammaLook.classic,
  Locale locale = arEG,
  GoRouter? router,
  bool background = true,
  AuthState? auth,
}) async {
  tester.view
    ..physicalSize = device.size * device.ratio
    ..devicePixelRatio = device.ratio
    ..padding = FakeViewPadding(
      top: device.top * device.ratio,
      bottom: device.bottom * device.ratio,
    )
    ..viewPadding = FakeViewPadding(
      top: device.top * device.ratio,
      bottom: device.bottom * device.ratio,
    );
  addTearDown(tester.view.reset);
  // Calls show only where the server runs LiveKit, so the store shots leave them out.
  SharedPreferences.setMockInitialValues({
    'flags_cache': const FeatureFlags({FlagKeys.voiceCalls: false}).toCache(),
    ...prefs,
  });
  final store = await Prefs.load();
  final routes =
      router ??
      GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(backgroundColor: Colors.transparent, body: screen),
          ),
        ],
        errorBuilder: (_, state) => const SizedBox.shrink(),
      );
  addTearDown(routes.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(store),
        authControllerProvider.overrideWith(() => FixedAuth(auth ?? memberAuth(name: 'منى'))),
        gameSocketProvider.overrideWithValue(null),
        sfxServiceProvider.overrideWithValue(SilentSfx()),
        analyticsProvider.overrideWithValue(SilentAnalytics()),
        ...overrides.cast(),
      ],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        routerConfig: routes,
        theme: buildLammaTheme(Brightness.light, look),
        locale: locale,
        supportedLocales: L10n.supportedLocales,
        localizationsDelegates: L10n.localizationsDelegates,
        builder: (context, child) => MotionScope(
          scale: MotionScale.off,
          child: background ? LammaBackground(child: child!) : child!,
        ),
      ),
    ),
  );
  await settleImages(tester);
}

/// Pumps frames and decodes every image on screen in real time, which fake time never does.
Future<void> settleImages(WidgetTester tester, {int rounds = 3}) async {
  for (var round = 0; round < rounds; round++) {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate()) {
        final image = element.widget as Image;
        await precacheImage(image.image, element);
      }
      for (final element in find.byType(DecoratedBox).evaluate()) {
        final decoration = (element.widget as DecoratedBox).decoration;
        if (decoration is BoxDecoration && decoration.image != null) {
          await precacheImage(decoration.image!.image, element);
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
  }
  await tester.pump(const Duration(milliseconds: 100));
}

/// Writes what is on screen to [path] as a PNG at the device's pixel size.
Future<void> shoot(WidgetTester tester, String path) async {
  await settleImages(tester, rounds: 1);
  final element = tester.binding.rootElement!;
  await tester.runAsync(() async {
    final image = await captureImage(element);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File(path)..createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
    stdout.writeln('wrote $path ${image.width}x${image.height}');
    image.dispose();
  });
}

/// Closes the screen and runs out the caches' timers, which a play leaves behind.
Future<void> finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(minutes: 31));
}
