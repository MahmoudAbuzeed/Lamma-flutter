import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/errors/error_presenter.dart';
import '../../core/flags/feature_flags.dart';
import '../../core/l10n/l10n.dart';
import '../../core/providers/core_providers.dart';
import '../../core/push/push_notification_service.dart';
import '../../core/theme/theme.dart';
import 'lamma_button.dart';
import 'mascot.dart';

/// Asks once, in the app's words, at a moment notifications obviously help
/// (a room is open), before the system prompt that iOS shows only once.
Future<void> maybeAskForPush(BuildContext context, WidgetRef ref) async {
  final prefs = ref.read(prefsProvider);
  if (prefs.pushAsked || !ref.read(flagProvider(FlagKeys.push))) return;
  final push = ref.read(pushNotificationServiceProvider);
  final permission = await push.permission();
  if (permission == PushPermission.unavailable) return;
  await prefs.setPushAsked(true);
  if (permission != PushPermission.notDetermined) return;
  if (!context.mounted) return;
  final yes = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    builder: (_) => const PushAskSheet(),
  );
  if (yes == true) await push.requestPermission();
}

/// The Settings switch: on asks the system (or sends the player to the
/// system Settings once they said no there), off tells the server to stop.
Future<void> setPushEnabled(BuildContext context, WidgetRef ref, bool on) async {
  final auth = ref.read(authControllerProvider.notifier);
  if (!on) {
    await auth.updateProfile({'pushEnabled': false});
    return;
  }
  final push = ref.read(pushNotificationServiceProvider);
  await ref.read(prefsProvider).setPushAsked(true);
  var permission = await push.permission();
  if (permission == PushPermission.notDetermined) permission = await push.requestPermission();
  if (permission == PushPermission.denied) {
    if (context.mounted) await showPushOffInSystem(context);
    return;
  }
  await auth.updateProfile({'pushEnabled': true});
}

Future<void> showPushOffInSystem(BuildContext context) async {
  final l10n = context.l10n;
  final open = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(l10n.notificationsOffInSystem),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.notNow)),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.openPhoneSettings)),
      ],
    ),
  );
  if (open != true) return;
  var ok = false;
  try {
    ok = await _systemSettings.invokeMethod<bool>('openNotificationSettings') ?? false;
  } on Exception {
    // No native side (tests, other platforms): the general link below.
  }
  if (!ok) ok = await launchUrl(Uri.parse('app-settings:'));
  if (!ok && context.mounted) showToast(context, l10n.notificationsOffInSystem);
}

const _systemSettings = MethodChannel('app.lamma/system_settings');

class PushAskSheet extends StatelessWidget {
  const PushAskSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(LammaSpace.xl, 0, LammaSpace.xl, LammaSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Mascot(size: 72, mood: MascotMood.happy),
            const SizedBox(height: LammaSpace.md),
            Text(
              l10n.pushAskTitle,
              style: LammaType.displayMd.copyWith(color: c.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.xs),
            Text(
              l10n.pushAskBody,
              style: LammaType.bodyLg.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.lg),
            LammaButton(
              label: l10n.pushAskYes,
              icon: const Icon(LammaIcons.bell),
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: LammaSpace.sm),
            LammaButton(
              label: l10n.notNow,
              kind: LammaButtonKind.ghost,
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    );
  }
}
