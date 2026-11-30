import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/audio/haptics_service.dart';
import '../../../../shared/audio/sfx_service.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';

/// What one value of the grid is to the player right now.
enum WagerCell { free, chosen, won, lost, spent }

/// The confidence values 1..[count]: each is played once in a game, on the
/// question the player trusts it with. Spent values keep the colour of how
/// they went. Numbers read left to right in every locale.
class WagerGrid extends ConsumerWidget {
  const WagerGrid({
    required this.count,
    required this.used,
    required this.outcomes,
    required this.chosen,
    required this.enabled,
    required this.onPick,
    super.key,
  });

  static const int columns = 5;
  static const double _cell = 46;
  static const double _gap = LammaSpace.sm;

  final int count;
  final List<int> used;

  /// Spent values that were answered: true won, false lost.
  final Map<int, bool> outcomes;
  final int? chosen;
  final bool enabled;
  final ValueChanged<int> onPick;

  WagerCell cellOf(int value) {
    if (value == chosen) return WagerCell.chosen;
    if (!used.contains(value)) return WagerCell.free;
    return switch (outcomes[value]) {
      true => WagerCell.won,
      false => WagerCell.lost,
      null => WagerCell.spent,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget cell(int value) {
      final state = cellOf(value);
      final tappable = enabled && (state == WagerCell.free || state == WagerCell.chosen);
      return _WagerValue(
        key: ValueKey('wager-$value'),
        value: value,
        state: state,
        dimmed: !enabled && state == WagerCell.free,
        onTap: tappable
            ? () {
                ref.read(hapticsProvider).tap();
                ref.read(sfxServiceProvider).play(Sfx.coin, volume: 0.6);
                onPick(value);
              }
            : null,
      );
    }

    final rows = (count / columns).ceil();
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var r = 0; r < rows; r++) ...[
          if (r > 0) const SizedBox(height: _gap),
          Row(
            children: [
              for (var col = 0; col < columns; col++)
                Expanded(
                  child: Center(
                    child: r * columns + col < count
                        ? cell(r * columns + col + 1)
                        : const SizedBox(width: _cell, height: _cell),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
    return RepaintBoundary(
      child: Directionality(textDirection: TextDirection.ltr, child: body),
    );
  }
}

class _WagerValue extends StatelessWidget {
  const _WagerValue({
    required this.value,
    required this.state,
    required this.dimmed,
    required this.onTap,
    super.key,
  });

  final int value;
  final WagerCell state;
  final bool dimmed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Only the value being chosen is solid: a spent one is pale, struck through and
    // marked with how it went, so it never reads as the current pick.
    final (fill, ink, edge) = switch (state) {
      WagerCell.free => (c.surface, c.saffronText, c.saffron),
      WagerCell.chosen => (c.saffron, c.onSaffron, c.saffron),
      WagerCell.won => (c.correctSoft, c.correct, c.correctSoft),
      WagerCell.lost => (c.wrongSoft, c.wrong, c.wrongSoft),
      WagerCell.spent => (c.surfaceRaised, c.textMuted, c.surfaceRaised),
    };
    final used = state == WagerCell.won || state == WagerCell.lost || state == WagerCell.spent;
    final mark = switch (state) {
      WagerCell.won => LammaIcons.checkCircle,
      WagerCell.lost => LammaIcons.cancelCircle,
      _ => null,
    };
    return Opacity(
      opacity: dimmed ? 0.5 : 1,
      child: Squishy(
        enabled: onTap != null,
        onTap: onTap,
        semanticLabel: '$value',
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: WagerGrid._cell,
              height: WagerGrid._cell,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: fill,
                shape: CircleBorder(side: BorderSide(color: edge, width: 1.5)),
              ),
              child: Text(
                '$value',
                style: LammaType.statMd.copyWith(
                  color: ink,
                  decoration: used ? TextDecoration.lineThrough : null,
                  decorationColor: ink,
                ),
                textDirection: TextDirection.ltr,
              ),
            ),
            if (mark != null)
              Positioned(
                top: -2,
                right: -2,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
                  child: Icon(mark, size: 16, color: ink),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The grid on its card, with its name and what it means one tap away.
class WagerCard extends StatelessWidget {
  const WagerCard({required this.grid, required this.hint, super.key});

  final WagerGrid grid;

  /// Shown while no value is chosen.
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      padding: const EdgeInsetsDirectional.fromSTEB(
        LammaSpace.lg,
        LammaSpace.sm,
        LammaSpace.sm,
        LammaSpace.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.confidencePoints,
                  style: LammaType.titleLg.copyWith(color: c.textPrimary),
                ),
              ),
              IconButton(
                tooltip: l10n.confidencePoints,
                onPressed: () => showWagerHelp(context),
                icon: Icon(LammaIcons.question, color: c.textSecondary),
              ),
            ],
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: LammaSpace.sm, bottom: LammaSpace.sm),
              child: Text(hint!, style: LammaType.bodySm.copyWith(color: c.textSecondary)),
            ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: LammaSpace.sm, top: LammaSpace.xs),
            child: grid,
          ),
        ],
      ),
    );
  }
}

void showWagerHelp(BuildContext context) =>
    showPartyHelp(context, title: context.l10n.confidencePoints, body: context.l10n.wagerHelpBody);

/// A short explanation on a sheet: a title, a paragraph and a way out.
void showPartyHelp(BuildContext context, {required String title, required String body}) {
  showModalBottomSheet<void>(
    context: context,
    builder: (ctx) {
      final c = ctx.colors;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(LammaSpace.gutter),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
              const SizedBox(height: LammaSpace.sm),
              Text(body, style: LammaType.bodyLg.copyWith(color: c.textSecondary)),
              const SizedBox(height: LammaSpace.lg),
              LammaButton(
                label: ctx.l10n.ok,
                kind: LammaButtonKind.secondary,
                size: LammaButtonSize.md,
                onPressed: () => Navigator.pop(ctx),
              ),
            ],
          ),
        ),
      );
    },
  );
}
