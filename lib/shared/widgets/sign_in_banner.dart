import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/l10n/l10n.dart';
import '../../core/providers/core_providers.dart';
import '../../core/router/routes.dart';
import '../../core/theme/theme.dart';
import 'glow_card.dart';
import 'lamma_button.dart';
import 'mascot.dart';

/// Guest-only nudge with a real sign-in button. Renders nothing for members.
class SignInBanner extends ConsumerWidget {
  const SignInBanner({super.key, this.body, this.compact = false});

  /// Why signing in helps here; defaults to the generic pitch.
  final String? body;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isGuest = ref.watch(authControllerProvider.select((s) => s.isGuest));
    if (!isGuest) return const SizedBox.shrink();
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      glow: GlowLevel.soft,
      accent: c.saffron,
      padding: const EdgeInsets.all(LammaSpace.md),
      child: Row(
        children: [
          Mascot(size: compact ? 40 : 56, mood: MascotMood.happy),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.signInTitle, style: LammaType.titleMd.copyWith(color: c.textPrimary)),
                if (!compact)
                  Text(
                    body ?? l10n.signInBody,
                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                  ),
              ],
            ),
          ),
          const SizedBox(width: LammaSpace.sm),
          LammaButton(
            label: l10n.signIn,
            size: LammaButtonSize.md,
            expand: false,
            onPressed: () => context.push(Routes.authUpgrade),
          ),
        ],
      ),
    );
  }
}
