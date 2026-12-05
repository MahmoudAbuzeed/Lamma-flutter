import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/auth/account_gate.dart';
import '../../core/errors/error_presenter.dart';
import '../../core/flags/feature_flags.dart';
import '../../core/l10n/l10n.dart';
import '../../core/providers/core_providers.dart';
import '../../core/router/routes.dart';
import '../../core/theme/theme.dart';
import 'lamma_button.dart';
import 'mascot.dart';
import 'sign_in_circles.dart';

export '../../core/auth/account_gate.dart' show AccountAction, needsAccount;

enum _GateChoice { signedIn, phone, email }

/// The one question before an action that may need an account: members and
/// open actions pass straight through, a guest is asked to sign in.
///
/// Answers whether [action] can go ahead now. Google and Apple finish inside
/// the sheet, so the caller carries on. A phone number and email take more
/// screens; they answer false and the player, back on the same screen as a
/// member, taps again.
Future<bool> ensureAccount(BuildContext context, WidgetRef ref, AccountAction action) async {
  if (!needsAccount(ref.read(authControllerProvider), action)) return true;
  final router = GoRouter.of(context);
  final choice = await showModalBottomSheet<_GateChoice>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => AccountGateSheet(action: action),
  );
  // The sheet is gone before the sign-up screens open: left under them, it
  // would come back when they close.
  switch (choice) {
    case _GateChoice.phone:
      unawaited(router.push(Routes.authUpgrade));
    case _GateChoice.email:
      unawaited(router.push(Routes.registerUpgrade));
    case _GateChoice.signedIn || null:
      break;
  }
  return choice == _GateChoice.signedIn;
}

/// Why this needs an account, and the ways to make one.
class AccountGateSheet extends ConsumerStatefulWidget {
  const AccountGateSheet({required this.action, super.key});

  final AccountAction action;

  @override
  ConsumerState<AccountGateSheet> createState() => _AccountGateSheetState();
}

class _AccountGateSheetState extends ConsumerState<AccountGateSheet> {
  String? _busy;
  String? _error;

  Future<void> _signIn(String key, Future<bool> Function() action) async {
    setState(() {
      _busy = key;
      _error = null;
    });
    try {
      final done = await action();
      if (done && mounted) Navigator.of(context).pop(_GateChoice.signedIn);
    } catch (e) {
      // A snackbar would draw behind the sheet.
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final auth = ref.read(authControllerProvider.notifier);
    final social = ref.read(socialSignInProvider);
    final reason = switch (widget.action) {
      AccountAction.publishQuiz => l10n.gatePublish,
      AccountAction.aiDraft => l10n.gateAiDraft,
      AccountAction.comment => l10n.gateComment,
      AccountAction.sendFriendRequest => l10n.gateFriend,
      AccountAction.subscribe => l10n.gateSubscribe,
      AccountAction.editProfile => l10n.gateEditProfile,
      AccountAction.joinLeague => l10n.gateLeague,
    };
    final phoneOn = ref.watch(flagProvider(FlagKeys.phoneAuth));
    final error = _error;
    void pop(_GateChoice choice) => Navigator.of(context).pop(choice);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(LammaSpace.xl, 0, LammaSpace.xl, LammaSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Mascot(size: 88, mood: MascotMood.happy),
            const SizedBox(height: LammaSpace.md),
            Text(
              l10n.gateTitle,
              style: LammaType.displayMd.copyWith(color: c.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.sm),
            Text(
              reason,
              style: LammaType.bodyLg.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.xs),
            Text(
              l10n.gateKeepsProgress,
              style: LammaType.labelMd.copyWith(color: c.textMuted),
              textAlign: TextAlign.center,
            ),
            if (error != null && error.isNotEmpty) ...[
              const SizedBox(height: LammaSpace.md),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: LammaType.labelLg.copyWith(color: c.wrong),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            const SizedBox(height: LammaSpace.lg),
            LammaButton(
              label: phoneOn ? l10n.signInWithPhone : l10n.signInWithEmail,
              icon: Icon(phoneOn ? LammaIcons.phone : LammaIcons.mail),
              onPressed: _busy != null
                  ? null
                  : () => pop(phoneOn ? _GateChoice.phone : _GateChoice.email),
            ),
            const SizedBox(height: LammaSpace.lg),
            SignInCircles(
              onGoogle: social.googleAvailable
                  ? () => _signIn('google', auth.signInWithGoogle)
                  : null,
              onApple: social.appleAvailable ? () => _signIn('apple', auth.signInWithApple) : null,
              onEmail: phoneOn ? () => pop(_GateChoice.email) : null,
              busy: switch (_busy) {
                'google' => SignInMethod.google,
                'apple' => SignInMethod.apple,
                _ => null,
              },
              enabled: _busy == null,
            ),
            const SizedBox(height: LammaSpace.md),
            LammaButton(
              label: l10n.notNow,
              kind: LammaButtonKind.ghost,
              size: LammaButtonSize.md,
              onPressed: _busy != null ? null : () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
