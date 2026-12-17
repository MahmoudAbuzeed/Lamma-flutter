import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/auth/auth_state.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';

/// Where a banned account lands, from any of the server's four signals (handoff 3.3): the
/// device is already signed out, and nothing here calls the server.
class BlockedScreen extends ConsumerWidget {
  const BlockedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final reason = ref.watch(
      authControllerProvider.select(
        (s) => s is SignedOut && s.reason == SignOutReason.blocked ? s.banReason : null,
      ),
    );
    return LammaScaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(LammaSpace.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              const Center(child: Mascot(mood: MascotMood.sad, size: 120)),
              const SizedBox(height: LammaSpace.lg),
              Text(
                l10n.blockedTitle,
                style: LammaType.displaySm.copyWith(color: c.textPrimary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: LammaSpace.md),
              Text(
                l10n.blockedBody,
                style: LammaType.bodyLg.copyWith(color: c.textSecondary),
                textAlign: TextAlign.center,
              ),
              if (reason != null && reason.isNotEmpty) ...[
                const SizedBox(height: LammaSpace.lg),
                GlowCard(
                  padding: const EdgeInsets.all(LammaSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.blockedReasonLabel,
                        style: LammaType.labelMd.copyWith(color: c.textMuted),
                      ),
                      const SizedBox(height: LammaSpace.xs),
                      Text(reason, style: LammaType.bodyLg.copyWith(color: c.textPrimary)),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              LammaButton(
                label: l10n.blockedBack,
                kind: LammaButtonKind.ghost,
                onPressed: () {
                  ref.read(authControllerProvider.notifier).leaveBlocked();
                  context.go(Routes.auth);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
