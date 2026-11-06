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
    return LammaScaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              const Spacer(),
              const Hero(
                tag: 'mascot',
                child: Mascot(size: 150, mood: MascotMood.happy),
              ),
              const SizedBox(height: 16),
              StaggerIn(
                index: 0,
                child: Text(
                  l10n.authTitle,
                  style: LammaType.displayXl.copyWith(color: c.textPrimary),
                ),
              ),
              const SizedBox(height: 8),
              StaggerIn(
                index: 1,
                child: Text(
                  l10n.authSubtitle,
                  style: LammaType.bodyLg.copyWith(color: c.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ),
              const Spacer(),
              StaggerIn(
                index: 2,
                child: LammaButton(
                  label: l10n.continueAsGuest,
                  icon: const Icon(Icons.sports_esports_rounded),
                  loading: _busy == 'guest',
                  onPressed: _busy != null ? null : () => _run('guest', auth.continueAsGuest),
                ),
              ),
              const SizedBox(height: 12),
              if (social.googleAvailable) ...[
                StaggerIn(
                  index: 3,
                  child: LammaButton(
                    label: l10n.signInWithGoogle,
                    kind: LammaButtonKind.secondary,
                    icon: const Icon(Icons.g_mobiledata_rounded),
                    loading: _busy == 'google',
                    onPressed: _busy != null ? null : () => _run('google', auth.signInWithGoogle),
                  ),
                ),
                const SizedBox(height: 12),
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
                const SizedBox(height: 12),
              ],
              StaggerIn(
                index: 5,
                child: LammaButton(
                  label: l10n.signInWithEmail,
                  kind: LammaButtonKind.ghost,
                  icon: const Icon(Icons.mail_outline_rounded),
                  onPressed: _busy != null ? null : () => context.push(Routes.login),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
