import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import 'auth_upgrade.dart';

/// Entry: guest first, then Google / Apple / email.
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
    final l10n = context.l10n;
    final c = context.colors;
    final auth = ref.read(authControllerProvider.notifier);
    final social = ref.read(socialSignInProvider);
    // A guest who tapped "Sign in": no guest button, a way back, and Google /
    // Apple first because they keep the guest's progress.
    final upgrade = inAuthUpgrade(context);
    return LammaScaffold(
      appBar: upgrade ? const LammaAppBar() : null,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl),
          child: Column(
            children: [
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
                  upgrade ? l10n.signInBody : l10n.authSubtitle,
                  style: LammaType.bodyLg.copyWith(color: c.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ),
              const Spacer(),
              if (!upgrade) ...[
                StaggerIn(
                  index: 2,
                  child: LammaButton(
                    label: l10n.continueAsGuest,
                    icon: const Icon(Icons.sports_esports_rounded),
                    loading: _busy == 'guest',
                    onPressed: _busy != null ? null : () => _run('guest', auth.continueAsGuest),
                  ),
                ),
                const SizedBox(height: LammaSpace.md),
              ],
              if (social.googleAvailable) ...[
                StaggerIn(
                  index: 3,
                  child: LammaButton(
                    label: l10n.signInWithGoogle,
                    kind: upgrade ? LammaButtonKind.primary : LammaButtonKind.secondary,
                    icon: const Icon(Icons.g_mobiledata_rounded),
                    loading: _busy == 'google',
                    onPressed: _busy != null ? null : () => _run('google', auth.signInWithGoogle),
                  ),
                ),
                const SizedBox(height: LammaSpace.md),
              ],
              if (social.appleAvailable) ...[
                StaggerIn(
                  index: 4,
                  child: LammaButton(
                    label: l10n.signInWithApple,
                    kind: LammaButtonKind.secondary,
                    icon: const Icon(Icons.apple_rounded),
                    loading: _busy == 'apple',
                    onPressed: _busy != null ? null : () => _run('apple', auth.signInWithApple),
                  ),
                ),
                const SizedBox(height: LammaSpace.md),
              ],
              StaggerIn(
                index: 5,
                child: LammaButton(
                  label: l10n.signInWithEmail,
                  kind: LammaButtonKind.ghost,
                  icon: const Icon(Icons.mail_outline_rounded),
                  onPressed: _busy != null
                      ? null
                      : () => context.push(keepAuthUpgrade(context, Routes.login)),
                ),
              ),
              if (upgrade) ...[
                const SizedBox(height: LammaSpace.sm),
                Text(
                  l10n.signInEmailNote,
                  style: LammaType.labelMd.copyWith(color: c.textMuted),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: LammaSpace.xl),
            ],
          ),
        ),
      ),
    );
  }
}
