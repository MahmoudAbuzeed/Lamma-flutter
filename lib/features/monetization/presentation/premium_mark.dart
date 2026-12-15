import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../data/subscription_repository.dart';

/// The mark of a premium pack on its cover: a lock while the player's plan is known not
/// to open premium packs, a crown otherwise. [locked] says it for a pack the server
/// already answered as locked.
class PremiumMark extends ConsumerWidget {
  const PremiumMark({super.key, this.size = 24, this.locked});

  final double size;
  final bool? locked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool shut = locked ?? ref.watch(premiumPacksLockedProvider);
    final l10n = context.l10n;
    return Semantics(
      label: shut ? l10n.premiumLockedMark : l10n.premiumMark,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: ShapeDecoration(color: context.colors.coin, shape: const CircleBorder()),
        child: Icon(
          shut ? LammaIcons.lock : LammaIcons.crown,
          size: size * 0.58,
          color: LammaPanes.ink,
        ),
      ),
    );
  }
}
