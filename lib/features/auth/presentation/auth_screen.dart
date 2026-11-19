import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/auth/auth_state.dart';
import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import 'auth_upgrade.dart';

/// The welcome screen. New players never see it: the intro makes them a guest
/// and opens the app. It is what a signed-out player lands on (after logging
/// out, an expired session, or when no guest could be made), and what a guest
/// opens to sign in.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  String? _busy;

  Future<void> _run(String key, Future<void> Function() action) async {
    setState(() => _busy = key);
    try {
      await action();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    // A guest who tapped "Sign in": a way back, no "continue without an
    // account" (they already are), and email leads to making an account.
    final upgrade = inAuthUpgrade(context);
    final guestOn = ref.watch(flagProvider(FlagKeys.guestPlay));
    final reason = ref.watch(
      authControllerProvider.select((s) => s is SignedOut ? s.reason : null),
    );
    final ended =
        reason == SignOutReason.sessionExpired || reason == SignOutReason.signedOutEverywhere;
    return LammaScaffold(
      appBar: upgrade ? const LammaAppBar() : null,
      body: SafeArea(
        // Fills the screen when there is room and scrolls when there is not: four
        // ways in at a large text size are taller than a short phone.
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  children: _content(context, upgrade: upgrade, guestOn: guestOn, ended: ended),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(
    BuildContext context, {
    required bool upgrade,
    required bool guestOn,
    required bool ended,
  }) {
    final l10n = context.l10n;
    final c = context.colors;
    final auth = ref.read(authControllerProvider.notifier);
    final social = ref.read(socialSignInProvider);
    final subtitle = switch ((upgrade, ended, guestOn)) {
      (true, _, _) => l10n.signInBody,
      (_, true, _) => l10n.authSessionEnded,
      (_, _, true) => l10n.authSubtitle,
      _ => l10n.signInBody,
    };

    // The first way to sign in on offer is the one the screen leads with.
    var leading = true;
    LammaButtonKind kind() {
      final k = leading ? LammaButtonKind.primary : LammaButtonKind.secondary;
      leading = false;
      return k;
    }

    return [
      const Spacer(),
      Hero(
        tag: 'mascot',
        child: Mascot(size: upgrade ? 110 : 150, mood: MascotMood.happy),
      ),
      const SizedBox(height: LammaSpace.lg),
      StaggerIn(
        index: 0,
        child: Text(
          upgrade ? l10n.signInTitle : l10n.authTitle,
          style: LammaType.displayXl.copyWith(color: c.textPrimary),
          textAlign: TextAlign.center,
        ),
      ),
      const SizedBox(height: LammaSpace.sm),
      StaggerIn(
        index: 1,
        child: Text(
          subtitle,
          style: LammaType.bodyLg.copyWith(color: c.textSecondary),
          textAlign: TextAlign.center,
        ),
      ),
      const Spacer(),
      if (social.googleAvailable) ...[
        StaggerIn(
          index: 2,
          child: LammaButton(
            label: l10n.signInWithGoogle,
            kind: kind(),
            icon: const Icon(LammaIcons.google),
            loading: _busy == 'google',
            onPressed: _busy != null ? null : () => _run('google', auth.signInWithGoogle),
          ),
        ),
        const SizedBox(height: LammaSpace.md),
      ],
      if (social.appleAvailable) ...[
        StaggerIn(
          index: 3,
          child: LammaButton(
            label: l10n.signInWithApple,
            kind: kind(),
            icon: const Icon(LammaIcons.apple),
            loading: _busy == 'apple',
            onPressed: _busy != null ? null : () => _run('apple', auth.signInWithApple),
          ),
        ),
        const SizedBox(height: LammaSpace.md),
      ],
      StaggerIn(
        index: 4,
        child: LammaButton(
          label: l10n.signInWithEmail,
          kind: kind(),
          icon: const Icon(LammaIcons.mail),
          onPressed: _busy != null
              ? null
              : () => context.push(upgrade ? Routes.registerUpgrade : Routes.login),
        ),
      ),
      if (upgrade) ...[
        const SizedBox(height: LammaSpace.sm),
        Text(
          l10n.signInEmailNote,
          style: LammaType.labelMd.copyWith(color: c.textMuted),
          textAlign: TextAlign.center,
        ),
      ] else if (guestOn) ...[
        const SizedBox(height: LammaSpace.md),
        StaggerIn(
          index: 5,
          child: LammaButton(
            label: l10n.continueAsGuest,
            kind: LammaButtonKind.ghost,
            loading: _busy == 'guest',
            onPressed: _busy != null ? null : () => _run('guest', auth.continueAsGuest),
          ),
        ),
      ],
      const SizedBox(height: LammaSpace.xl),
    ];
  }
}
