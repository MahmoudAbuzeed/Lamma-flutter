import 'dart:async';
import 'dart:developer' as developer;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../core/errors/error_reporter.dart';
import '../core/providers/core_providers.dart';
import '../core/storage/prefs.dart';
import '../core/storage/token_store.dart';
import '../shared/audio/sfx_service.dart';
import 'lamma_app.dart';

Future<void> bootstrap() async {
  ErrorReporter? reporter;
  await runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
      final prefs = await Prefs.load();
      final tokens = TokenStore();
      await tokens.load();
      final container = ProviderContainer(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          tokenStoreProvider.overrideWithValue(tokens),
        ],
      );
      reporter = ErrorReporter(container.read(analyticsProvider).track);
      if (tokens.loadError case final error?) reporter?.record(error, null, source: 'keychain');
      final presentFlutterError = FlutterError.onError;
      FlutterError.onError = (details) {
        presentFlutterError?.call(details);
        reporter?.record(details.exception, details.stack, source: 'flutter');
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        developer.log('uncaught', error: error, stackTrace: stack, name: 'app');
        reporter?.record(error, stack, source: 'platform');
        return true;
      };
      unawaited(container.read(sfxServiceProvider).warmUp());
      runApp(UncontrolledProviderScope(container: container, child: const LammaApp()));
    },
    (error, stack) {
      developer.log('uncaught', error: error, stackTrace: stack, name: 'app');
      reporter?.record(error, stack, source: 'zone');
    },
  );
}
