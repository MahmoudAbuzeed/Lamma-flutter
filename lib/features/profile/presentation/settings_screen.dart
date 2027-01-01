import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/env.dart';
import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/push/push_notification_service.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../monetization/data/store_client.dart';
import '../../monetization/data/subscription_repository.dart';

/// Settings, grouped: account, preferences, play, about; session actions last.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final locale = ref.watch(localeControllerProvider);
    final theme = ref.watch(themeModeControllerProvider);
    final look = ref.watch(themeLookControllerProvider);
    final sound = ref.watch(soundEnabledProvider);
    final haptics = ref.watch(hapticsEnabledProvider);
    final heartbeat = ref.watch(timerHeartbeatProvider);
    final reduceMotion = ref.watch(reduceMotionSettingProvider);
    final pushOn = ref.watch(flagProvider(FlagKeys.push));
    final storeOpen = ref.watch(storeOpenProvider);
    final version = ref.watch(packageInfoProvider).value;
    final auth = ref.watch(authControllerProvider);
    final notifier = ref.read(authControllerProvider.notifier);
    final member = auth.isSignedIn && !auth.isGuest;
    const gap = SizedBox(height: LammaSpace.xl);
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.settings),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          LammaSpace.gutter,
          LammaSpace.sm,
          LammaSpace.gutter,
          LammaSpace.xxl,
        ),
        children: [
          if (auth.isGuest) ...[const SignInBanner(), gap],
          if (member) ...[
            RowGroup(
              title: l10n.account,
              children: [
                LammaListRow(
                  icon: LammaIcons.user,
                  title: l10n.editProfile,
                  onTap: () => context.push(Routes.editProfile),
                ),
                if (storeOpen)
                  LammaListRow(
                    icon: LammaIcons.crown,
                    accent: context.colors.coinText,
                    title: l10n.plans,
                    onTap: () => context.push(Routes.plans),
                  ),
              ],
            ),
            gap,
          ],
          RowGroup(
            title: l10n.preferences,
            children: [
              _ChoiceRow(
                icon: LammaIcons.translate,
                title: l10n.language,
                child: SegmentedButton<AppLocale>(
                  showSelectedIcon: false,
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
              _ChoiceRow(
                icon: LammaIcons.sparkle,
                title: l10n.lookTitle,
                child: SegmentedButton<LammaLook>(
                  showSelectedIcon: false,
                  segments: [
                    for (final (value, label) in [
                      (LammaLook.classic, l10n.lookClassic),
                      (LammaLook.blossom, l10n.lookBlossom),
                    ])
                      ButtonSegment(
                        value: value,
                        icon: LookDot(look: value),
                        label: Text(label),
                      ),
                  ],
                  selected: {look},
                  onSelectionChanged: (s) => ref
                      .read(themeLookControllerProvider.notifier)
                      .set(s.first, source: 'settings'),
                ),
              ),
              _ChoiceRow(
                icon: LammaIcons.palette,
                title: l10n.theme,
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: ThemeMode.light, label: Text(l10n.themeLight)),
                    ButtonSegment(value: ThemeMode.dark, label: Text(l10n.themeDark)),
                    ButtonSegment(value: ThemeMode.system, label: Text(l10n.themeSystem)),
                  ],
                  selected: {theme},
                  onSelectionChanged: (s) =>
                      ref.read(themeModeControllerProvider.notifier).set(s.first),
                ),
              ),
            ],
          ),
          gap,
          RowGroup(
            title: l10n.playSettings,
            children: [
              // Guests get invites too, so the switch is there for anyone signed in.
              if (pushOn && auth.isSignedIn)
                LammaSwitchRow(
                  icon: LammaIcons.bell,
                  title: l10n.notifications,
                  subtitle: l10n.notificationsSubtitle,
                  value:
                      (auth.user?.pushEnabled ?? true) &&
                      ref.watch(pushPermissionProvider).value == PushPermission.granted,
                  onChanged: (v) async {
                    try {
                      await setPushEnabled(context, ref, v);
                    } catch (e) {
                      if (context.mounted) showError(context, e);
                    }
                    ref.invalidate(pushPermissionProvider);
                  },
                ),
              LammaSwitchRow(
                icon: LammaIcons.volume,
                title: l10n.sound,
                value: sound,
                onChanged: (v) => ref.read(soundEnabledProvider.notifier).set(v),
              ),
              LammaSwitchRow(
                icon: LammaIcons.vibrate,
                title: l10n.haptics,
                value: haptics,
                onChanged: (v) => ref.read(hapticsEnabledProvider.notifier).set(v),
              ),
              LammaSwitchRow(
                icon: LammaIcons.pulse,
                title: l10n.timerHeartbeat,
                value: heartbeat,
                onChanged: (v) => ref.read(timerHeartbeatProvider.notifier).set(v),
              ),
              LammaSwitchRow(
                icon: LammaIcons.motionOff,
                title: l10n.reduceMotion,
                value: reduceMotion,
                onChanged: (v) => ref.read(reduceMotionSettingProvider.notifier).set(v),
              ),
            ],
          ),
          if (auth.isSignedIn) ...[
            gap,
            RowGroup(
              children: [
                LammaListRow(
                  icon: LammaIcons.block,
                  title: l10n.blockedUsers,
                  onTap: () => context.push(Routes.blockedUsers),
                ),
              ],
            ),
          ],
          gap,
          RowGroup(
            title: l10n.aboutApp,
            children: [
              LammaListRow(
                icon: LammaIcons.info,
                title: l10n.appName,
                subtitle: version == null
                    ? null
                    : l10n.version('${version.version} (${version.buildNumber})'),
              ),
              LammaListRow(icon: LammaIcons.globe, title: l10n.naturalEarthCredit),
              if (Env.privacyUrl.isNotEmpty)
                LammaListRow(
                  icon: LammaIcons.lock,
                  title: l10n.privacyPolicy,
                  onTap: () => _openLegal(Env.privacyUrl),
                ),
              if (Env.termsUrl.isNotEmpty)
                LammaListRow(
                  icon: LammaIcons.listChecks,
                  title: l10n.termsOfUse,
                  onTap: () => _openLegal(Env.termsUrl),
                ),
              if (Env.isDev)
                LammaListRow(
                  icon: LammaIcons.bug,
                  title: l10n.debugMenu,
                  subtitle: l10n.developer,
                  onTap: () => context.push(Routes.debug),
                ),
            ],
          ),
          if (auth.isSignedIn) ...[
            gap,
            LammaButton(
              label: l10n.logout,
              icon: const Icon(LammaIcons.signOut),
              kind: LammaButtonKind.secondary,
              size: LammaButtonSize.md,
              onPressed: () => _logout(context, ref),
            ),
            // A guest is on this phone only.
            if (member) ...[
              const SizedBox(height: LammaSpace.md),
              LammaButton(
                label: l10n.logoutEverywhere,
                kind: LammaButtonKind.ghost,
                size: LammaButtonSize.md,
                onPressed: () => _logout(context, ref, everywhere: true),
              ),
            ],
            if (member) ...[
              const SizedBox(height: LammaSpace.md),
              LammaButton(
                label: l10n.deleteAccount,
                kind: LammaButtonKind.danger,
                size: LammaButtonSize.md,
                onPressed: () => _confirmDelete(context, ref),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _openLegal(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.inAppBrowserView);
  }

  /// A guest has no way back in: logging out is the end of that account, so
  /// it asks first and offers the way to keep it.
  Future<void> _logout(BuildContext context, WidgetRef ref, {bool everywhere = false}) async {
    final notifier = ref.read(authControllerProvider.notifier);
    if (!ref.read(authControllerProvider).isGuest) {
      return await notifier.signOut(everywhere: everywhere);
    }
    final l10n = context.l10n;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.guestLogoutTitle),
        content: Text(l10n.guestLogoutBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'leave'),
            style: TextButton.styleFrom(foregroundColor: ctx.colors.wrong),
            child: Text(l10n.guestLogoutConfirm),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'account'), child: Text(l10n.register)),
        ],
      ),
    );
    if (choice == 'leave') {
      await notifier.signOut(everywhere: everywhere);
    } else if (choice == 'account' && context.mounted) {
      unawaited(context.push(Routes.authUpgrade));
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    const phrase = 'DELETE MY ACCOUNT';
    final ctrl = TextEditingController();
    // The store keeps billing a subscription whose account is gone.
    final storeSubscription = ref.read(entitlementsProvider).value?.managedInStore ?? false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.deleteAccount),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.deleteAccountBody(phrase)),
            if (storeSubscription) ...[
              const SizedBox(height: LammaSpace.md),
              Text(
                l10n.deleteAccountStoreNote(
                  ref.read(storePlatformProvider).accountName,
                  ref.read(storePlatformProvider).storeName,
                ),
                style: LammaType.bodyMd.copyWith(color: ctx.colors.wrong),
              ),
            ],
            const SizedBox(height: LammaSpace.md),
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

/// Row title with a full-width choice control under it.
class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({required this.icon, required this.title, required this.child});

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LammaListRow(icon: icon, title: title),
        Padding(
          padding: const EdgeInsets.fromLTRB(LammaSpace.lg, 0, LammaSpace.lg, LammaSpace.lg),
          child: child,
        ),
      ],
    );
  }
}
