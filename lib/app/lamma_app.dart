import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../core/l10n/l10n.dart';
import '../core/providers/core_providers.dart';
import '../core/router/app_router.dart';
import '../core/theme/theme.dart';
import '../features/moderation/presentation/warning_gate.dart';
import '../features/push/notify_banner.dart';
import '../shared/motion/motion.dart';
import 'app_lifecycle.dart';

class LammaApp extends ConsumerWidget {
  const LammaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeControllerProvider);
    final themeMode = ref.watch(themeModeControllerProvider);
    final look = ref.watch(themeLookControllerProvider);
    final motion = ref.watch(motionScaleProvider);
    final router = ref.watch(routerProvider);
    ref.listen(pushDevicesProvider, (_, _) {});
    return AppLifecycle(
      child: MaterialApp.router(
        title: 'Lamma',
        debugShowCheckedModeBanner: false,
        routerConfig: router,
        locale: locale.locale,
        supportedLocales: L10n.supportedLocales,
        localizationsDelegates: const [
          ...L10n.localizationsDelegates,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: buildLammaTheme(Brightness.light, look),
        darkTheme: buildLammaTheme(Brightness.dark, look),
        themeMode: themeMode,
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          final dark = Theme.of(context).brightness == Brightness.dark;
          // Screens without an AppBar (tab roots, play) take the status bar style from here;
          // an AppBar or the splash's own AnnotatedRegion overrides it.
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
            child: MotionScope(
              scale: motion,
              child: MediaQuery(
                data: mq.copyWith(
                  textScaler: mq.textScaler.clamp(minScaleFactor: 0.9, maxScaleFactor: 1.4),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(child: child ?? const SizedBox.shrink()),
                    const NotifyBannerHost(),
                    const WarningGate(),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
