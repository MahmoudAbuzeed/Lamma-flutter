import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../monetization/data/subscription_repository.dart';
import '../../monetization/presentation/premium_gate.dart';
import '../../monetization/presentation/premium_mark.dart';
import '../domain/game.dart';

/// What a game is played with: its own pictures or words, or one of its extra sets. A set the
/// player's plan does not open offers the way to open it, and is picked only once it does.
/// Nothing for a game with no set here.
class GameSetPicker extends ConsumerWidget {
  const GameSetPicker({
    required this.sets,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<GameSet> sets;

  /// Null for the game's own.
  final GameSet? selected;
  final ValueChanged<GameSet?> onChanged;

  Future<void> _pick(BuildContext context, WidgetRef ref, GameSet? set) async {
    if (set == selected) return;
    final shut = (set?.isPremium ?? false) && ref.read(premiumPacksLockedProvider);
    if (shut && !await offerPremium(context, ref)) return;
    onChanged(set);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (sets.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: l10n.gameSets, padding: EdgeInsets.zero),
        const SizedBox(height: LammaSpace.sm),
        Wrap(
          spacing: LammaSpace.sm,
          runSpacing: LammaSpace.sm,
          children: [
            _SetChip(
              key: const ValueKey('set-own'),
              label: l10n.gameSetOwn,
              selected: selected == null,
              onTap: () => _pick(context, ref, null),
            ),
            for (final s in sets)
              _SetChip(
                key: ValueKey('set-${s.key}'),
                label: s.name,
                premium: s.isPremium,
                selected: s.key == selected?.key,
                onTap: () => _pick(context, ref, s),
              ),
          ],
        ),
      ],
    );
  }
}

class _SetChip extends StatelessWidget {
  const _SetChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
    this.premium = false,
  });

  final String label;
  final bool selected;
  final bool premium;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: GlowCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
        borderSide: selected ? BorderSide(color: c.saffron, width: 2) : null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (premium) ...[const PremiumMark(size: 22), const SizedBox(width: LammaSpace.sm)],
            Flexible(
              child: Text(
                label,
                style: LammaType.titleMd.copyWith(color: selected ? c.saffronText : c.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
