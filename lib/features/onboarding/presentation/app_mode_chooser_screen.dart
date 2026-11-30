import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/app_mode/app_mode_controller.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';

/// The entry's two doors: play alone or with people. Shown once, before the first visit to
/// Home; the switch on Home changes the answer later.
///
/// The one screen with two large panes: it is a choice between equals, so neither door can
/// be the paper one.
class AppModeChooserScreen extends ConsumerWidget {
  const AppModeChooserScreen({super.key});

  static const Key soloDoorKey = Key('app-mode-door-solo');
  static const Key partyDoorKey = Key('app-mode-door-party');

  static const double _minDoorHeight = 132;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;

    void choose(AppMode appMode) {
      ref.read(hapticsProvider).light();
      unawaited(ref.read(appModeControllerProvider.notifier).set(appMode));
      ref.read(analyticsProvider).track('app_mode_chosen', props: {'app_mode': appMode.name});
      context.go(Routes.home);
    }

    return LammaScaffold(
      ambient: true,
      body: SafeArea(
        child: LayoutBuilder(
          // Fills a tall phone; scrolls when a short one at a large text size cannot hold it.
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: LammaSpace.gutter,
              vertical: LammaSpace.lg,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight - 2 * LammaSpace.lg),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(
                      child: Hero(
                        tag: 'mascot',
                        child: Mascot(size: 96, mood: MascotMood.wave),
                      ),
                    ),
                    const SizedBox(height: LammaSpace.md),
                    Text(
                      l10n.appModeChooserTitle,
                      style: LammaType.displayMd.copyWith(color: c.textPrimary),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: LammaSpace.lg),
                    Expanded(
                      child: StaggerIn(
                        index: 0,
                        child: _Door(
                          key: soloDoorKey,
                          hue: PaneHue.teal,
                          emoji: '🎯',
                          title: l10n.appModeSolo,
                          body: l10n.appModeSoloBody,
                          onTap: () => choose(AppMode.solo),
                        ),
                      ),
                    ),
                    const SizedBox(height: LammaSpace.md),
                    Expanded(
                      child: StaggerIn(
                        index: 1,
                        child: _Door(
                          key: partyDoorKey,
                          hue: PaneHue.ruby,
                          emoji: '🎉',
                          title: l10n.appModeParty,
                          body: ref.watch(flagProvider(FlagKeys.voiceCalls))
                              ? l10n.playTogetherBody
                              : l10n.playTogetherBodyNoCalls,
                          onTap: () => choose(AppMode.party),
                        ),
                      ),
                    ),
                    const SizedBox(height: LammaSpace.md),
                    Text(
                      l10n.appModeChooserHint,
                      style: LammaType.labelLg.copyWith(color: c.textSecondary),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Door extends StatelessWidget {
  const _Door({
    required this.hue,
    required this.emoji,
    required this.title,
    required this.body,
    required this.onTap,
    super.key,
  });

  final PaneHue hue;
  final String emoji;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(hue);
    return Semantics(
      button: true,
      label: '$title. $body',
      onTap: onTap,
      excludeSemantics: true,
      child: GlassPane(
        hue: hue,
        radius: LammaRadius.xl,
        onTap: onTap,
        glowAt: AlignmentDirectional.centerStart,
        // The pane lays its child out loosely; expanding keeps the row centred in a tall door.
        child: SizedBox.expand(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppModeChooserScreen._minDoorHeight - 2 * LammaSpace.lg,
            ),
            child: Row(
              children: [
                LammaEmoji(emoji, size: 64),
                const SizedBox(width: LammaSpace.lg),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: LammaType.displayLg.copyWith(color: pane.on)),
                      const SizedBox(height: LammaSpace.xs),
                      Text(body, style: LammaType.bodyMd.copyWith(color: pane.onMuted)),
                    ],
                  ),
                ),
                const SizedBox(width: LammaSpace.sm),
                Icon(LammaIcons.chevronEnd, size: LammaIconSize.md, color: pane.onMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
