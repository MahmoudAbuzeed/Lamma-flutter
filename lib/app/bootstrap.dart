import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:ui';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../core/config/firebase_app.dart';
import '../core/errors/error_reporter.dart';
import '../core/providers/core_providers.dart';
import '../core/router/app_router.dart';
import '../core/storage/prefs.dart';
import '../core/storage/token_store.dart';
import '../features/push/notify_banner.dart';
import '../shared/audio/sfx_service.dart';
import '../shared/widgets/mascot.dart';
import 'lamma_app.dart';

Future<void> bootstrap() async {
  ErrorReporter? reporter;
  await runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);

      await initializeFirebase();

      final prefs = await Prefs.load();
      final tokens = TokenStore();
      await tokens.load();
      // The keychain outlives an uninstall and the preferences don't: a session
      // with no intro behind it belongs to an earlier install, maybe of another
      // server, and the new one starts at the intro.
      if (!prefs.onboardingDone && tokens.hasSession) await tokens.clear();
      final googleServicesAvailable = await _googleServicesAvailable();
      final container = ProviderContainer(
        overrides: [
          googleServicesAvailableProvider.overrideWithValue(googleServicesAvailable),
          prefsProvider.overrideWithValue(prefs),
          tokenStoreProvider.overrideWithValue(tokens),
        ],
      );
      reporter = container.read(errorReporterProvider);
      if (tokens.loadError case final error?) {
        reporter?.record(error, null, source: 'keychain');
      }
      final presentFlutterError = FlutterError.onError;
      FlutterError.onError = (details) {
        presentFlutterError?.call(details);
        reporter?.record(details.exception, details.stack, source: 'flutter');
        FirebaseCrashlytics.instance.recordFlutterFatalError(details);
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        developer.log('uncaught', error: error, stackTrace: stack, name: 'app');
        reporter?.record(error, stack, source: 'platform');
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        return true;
      };
      unawaited(container.read(sfxServiceProvider).warmUp());
      unawaited(
        container
            .read(pushNotificationServiceProvider)
            .initialize(
              onNotificationOpened: (message) {
                final data = message.data;
                final kind = data['kind'] as String? ?? 'notify';
                final path = notifyPath(kind, data);
                if (path != null) {
                  unawaited(container.read(routerProvider).push(path));
                }
              },
            ),
      );
      runApp(UncontrolledProviderScope(container: container, child: const LammaApp()));
      // After launch has settled, so the first frames are not competing with it.
      unawaited(Future<void>.delayed(const Duration(seconds: 3), Mascot.precacheAll));
    },
    (error, stack) {
      developer.log('uncaught', error: error, stackTrace: stack, name: 'app');
      reporter?.record(error, stack, source: 'zone');
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    },
  );
}

Future<bool> _googleServicesAvailable() async {
  if (!Platform.isAndroid) return true;
  const channel = MethodChannel('lamma/google_play_services');
  try {
    return await channel.invokeMethod<bool>('isAvailable') ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
