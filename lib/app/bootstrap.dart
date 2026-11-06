import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../core/providers/core_providers.dart';
import '../core/storage/prefs.dart';
import '../core/storage/token_store.dart';
import '../shared/audio/sfx_service.dart';
import 'lamma_app.dart';

Future<void> bootstrap() async {
  await runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
      final prefs = await Prefs.load();
      final tokens = TokenStore();
      await tokens.load();
      final container = ProviderContainer(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          tokenStoreProvider.overrideWithValue(tokens),
        ],
      );
      unawaited(container.read(sfxServiceProvider).warmUp());
      runApp(UncontrolledProviderScope(container: container, child: const LammaApp()));
    },
    (error, stack) {
      developer.log('uncaught', error: error, stackTrace: stack, name: 'app');
    },
  );
}
