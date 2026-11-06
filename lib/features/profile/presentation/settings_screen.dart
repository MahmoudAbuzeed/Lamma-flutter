import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/config/env.dart';
import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final locale = ref.watch(localeControllerProvider);
    final theme = ref.watch(themeModeControllerProvider);
    final sound = ref.watch(soundEnabledProvider);
    final haptics = ref.watch(hapticsEnabledProvider);
    final heartbeat = ref.watch(timerHeartbeatProvider);
    final reduceMotion = ref.watch(reduceMotionSettingProvider);
    final pushOn = ref.watch(flagProvider(FlagKeys.push));
    final plansOn = ref.watch(flagProvider(FlagKeys.subscription));
    final auth = ref.watch(authControllerProvider);
    final notifier = ref.read(authControllerProvider.notifier);
    return LammaScaffold(
      appBar: AppBar(title: Text(l10n.settings), backgroundColor: Colors.transparent),
      body: ListView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        children: [
          _Section(
            title: l10n.language,
            child: SegmentedButton<AppLocale>(
              segments: [
                ButtonSegment(value: AppLocale.arEG, label: Text(l10n.languageArEg)),
                ButtonSegment(value: AppLocale.ar, label: Text(l10n.languageAr)),
                ButtonSegment(value: AppLocale.en, label: Text(l10n.languageEn)),
              ],
              selected: {locale},
              onSelectionChanged: (s) async {
                try {
                  await notifier.setLocale(s.first);
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
            ),
          ),
          _Section(
            title: l10n.theme,
            child: SegmentedButton<ThemeMode>(
              segments: [
                ButtonSegment(value: ThemeMode.dark, label: Text(l10n.themeDark)),
                ButtonSegment(value: ThemeMode.light, label: Text(l10n.themeLight)),
                ButtonSegment(value: ThemeMode.system, label: Text(l10n.themeSystem)),
              ],
              selected: {theme},
              onSelectionChanged: (s) =>
                  ref.read(themeModeControllerProvider.notifier).set(s.first),
            ),
          ),
          _Toggle(
            label: l10n.sound,
            value: sound,
            onChanged: (v) => ref.read(soundEnabledProvider.notifier).set(v),
          ),
          _Toggle(
            label: l10n.haptics,
            value: haptics,
            onChanged: (v) => ref.read(hapticsEnabledProvider.notifier).set(v),
          ),
          _Toggle(
            label: l10n.timerHeartbeat,
            value: heartbeat,
            onChanged: (v) => ref.read(timerHeartbeatProvider.notifier).set(v),
          ),
          _Toggle(
            label: l10n.reduceMotion,
            value: reduceMotion,
            onChanged: (v) => ref.read(reduceMotionSettingProvider.notifier).set(v),
          ),
          if (pushOn && auth.isSignedIn && !auth.isGuest)
            _Toggle(
              label: l10n.notifications,
              value: auth.user?.pushEnabled ?? true,
              onChanged: (v) async {
                try {
                  await notifier.updateProfile({'pushEnabled': v});
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
            ),
          if (plansOn && auth.isSignedIn && !auth.isGuest)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GlowCard(
                onTap: () => context.push(Routes.plans),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Text(
                      '💎  ${l10n.plans}',
                      style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    ),
                    const Spacer(),
                    Icon(Icons.chevron_right_rounded, color: c.textMuted),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 24),
          if (auth.isSignedIn) ...[
            LammaButton(
              label: l10n.logout,
              kind: LammaButtonKind.secondary,
              onPressed: () => notifier.signOut(),
            ),
            const SizedBox(height: 10),
            LammaButton(
              label: l10n.logoutEverywhere,
              kind: LammaButtonKind.ghost,
              onPressed: () => notifier.signOut(everywhere: true),
            ),
            const SizedBox(height: 10),
            if (!auth.isGuest)
              LammaButton(
                label: l10n.deleteAccount,
                kind: LammaButtonKind.danger,
                onPressed: () => _confirmDelete(context, ref),
              ),
          ],
          if (Env.isDev) ...[
            const SizedBox(height: 24),
            TextButton(
              onPressed: () => context.push(Routes.debug),
              child: Text(l10n.debugMenu, style: LammaType.labelLg.copyWith(color: c.textMuted)),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    const phrase = 'DELETE MY ACCOUNT';
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.deleteAccount),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.deleteAccountBody(phrase)),
            const SizedBox(height: 12),
            TextField(controller: ctrl, textDirection: TextDirection.ltr),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim() == phrase),
            child: Text(l10n.deleteAccount),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await ref.read(authControllerProvider.notifier).deleteAccount();
      } catch (e) {
        if (context.mounted) showError(context, e);
      }
    }
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: child),
        ],
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlowCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label, style: LammaType.titleMd.copyWith(color: c.textPrimary)),
          value: value,
          onChanged: onChanged,
        ),
      ),
    );
  }
}
