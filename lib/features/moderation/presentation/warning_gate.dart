import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/pending_warnings.dart';

/// A warning from the moderators covers every screen until the player says they understand.
/// It sits over the navigator, so the back button and taps outside cannot close it.
class WarningGate extends ConsumerStatefulWidget {
  const WarningGate({super.key});

  @override
  ConsumerState<WarningGate> createState() => _WarningGateState();
}

class _WarningGateState extends ConsumerState<WarningGate> {
  bool _busy = false;

  Future<void> _ack(String id) async {
    setState(() => _busy = true);
    try {
      await ref.read(pendingWarningsProvider.notifier).acknowledge(id);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = ref.watch(pendingWarningsProvider);
    if (pending.isEmpty) return const SizedBox.shrink();
    final w = pending.first;
    final l10n = context.l10n;
    final c = context.colors;
    return Positioned.fill(
      child: Material(
        color: c.canvas.withValues(alpha: 0.88),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(LammaSpace.gutter),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: GlowCard(
                  key: const ValueKey('warning-gate'),
                  padding: const EdgeInsets.all(LammaSpace.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: Mascot(mood: MascotMood.oops, size: 96)),
                      const SizedBox(height: LammaSpace.md),
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.warningTitle,
                          style: LammaType.displaySm.copyWith(color: c.textPrimary),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: LammaSpace.sm),
                      Text(
                        l10n.warningBody,
                        style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                        textAlign: TextAlign.center,
                      ),
                      if (w.reason.trim().isNotEmpty) ...[
                        const SizedBox(height: LammaSpace.md),
                        Container(
                          padding: const EdgeInsets.all(LammaSpace.md),
                          decoration: ShapeDecoration(
                            color: c.wrong.withValues(alpha: 0.10),
                            shape: LammaShape.squircle(LammaRadius.md),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.warningReasonLabel,
                                style: LammaType.labelMd.copyWith(color: c.textSecondary),
                              ),
                              const SizedBox(height: LammaSpace.xs),
                              Text(
                                w.reason.trim(),
                                style: LammaType.bodyLg.copyWith(color: c.textPrimary),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: LammaSpace.md),
                      Text(
                        l10n.warningNext,
                        style: LammaType.labelMd.copyWith(color: c.textMuted),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: LammaSpace.lg),
                      LammaButton(
                        key: const ValueKey('warning-ack'),
                        label: l10n.warningAck,
                        loading: _busy,
                        onPressed: _busy ? null : () => _ack(w.id),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
