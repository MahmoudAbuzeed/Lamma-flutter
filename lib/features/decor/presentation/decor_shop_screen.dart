import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/decor/table_top.dart';
import '../../../shared/decor/win_show.dart';
import '../../../shared/widgets/widgets.dart';
import '../../progress/data/progress_repository.dart';
import '../data/decor_repository.dart';
import '../domain/decor.dart';

/// What coins buy: a frame for the player's picture, a table for the room
/// they host, and what everyone sees when they win. Coins are earned only.
class DecorShopScreen extends ConsumerWidget {
  const DecorShopScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(decorControllerProvider);
    final shop = async.value;
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.decorShop),
      body: shop == null
          ? Center(
              child: switch (async) {
                AsyncError(:final error) => EmptyState(
                  mood: MascotMood.sad,
                  title: describeError(context, error),
                  actionLabel: l10n.retry,
                  onAction: () => ref.invalidate(decorControllerProvider),
                ),
                _ => const Mascot(size: 120, mood: MascotMood.thinking),
              },
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                LammaSpace.gutter,
                LammaSpace.sm,
                LammaSpace.gutter,
                LammaSpace.xxl,
              ),
              children: [
                _Purse(coins: shop.coins),
                for (final (kind, title, hint) in [
                  (DecorKind.frame, l10n.decorFrames, l10n.decorFrameHint),
                  (DecorKind.table, l10n.decorTables, l10n.decorTableHint),
                  (DecorKind.celebration, l10n.decorWins, l10n.decorWinHint),
                ])
                  if (shop.of(kind) case final items when items.isNotEmpty) ...[
                    const SizedBox(height: LammaSpace.xl),
                    SectionHeader(title: title, subtitle: hint, padding: EdgeInsets.zero),
                    const SizedBox(height: LammaSpace.md),
                    _Grid(items: items, wearing: shop.wearing),
                  ],
              ],
            ),
    );
  }
}

class _Purse extends StatelessWidget {
  const _Purse({required this.coins});

  final int coins;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GlowCard(
      child: Row(
        children: [
          const LammaEmoji('🪙', size: 40),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$coins',
                  style: LammaType.statLg.copyWith(color: c.textPrimary),
                  textDirection: TextDirection.ltr,
                ),
                Text(
                  context.l10n.decorShopLine,
                  style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.items, required this.wearing});

  final List<Decor> items;
  final Wearing wearing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final across = (box.maxWidth / 150).floor().clamp(2, 5);
      final width = (box.maxWidth - (across - 1) * LammaSpace.sm) / across;
      return Wrap(
        spacing: LammaSpace.sm,
        runSpacing: LammaSpace.sm,
        children: [
          for (final item in items)
            SizedBox(
              width: width,
              child: _Tile(item: item, on: wearing.has(item)),
            ),
        ],
      );
    },
  );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.item, required this.on});

  final Decor item;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      key: ValueKey('decor-${item.key}'),
      padding: const EdgeInsets.all(LammaSpace.sm),
      borderSide: on ? BorderSide(color: c.saffron, width: 2) : null,
      onTap: () => unawaited(showDecorSheet(context, item)),
      child: Column(
        children: [
          DecorPicture(item: item, height: 96),
          const SizedBox(height: LammaSpace.sm),
          Text(
            item.name,
            style: LammaType.titleMd.copyWith(color: c.textPrimary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: LammaSpace.xs),
          if (item.owned)
            Text(
              on ? l10n.decorOn : l10n.decorOwned,
              style: LammaType.labelLg.copyWith(color: on ? c.saffronText : c.textSecondary),
            )
          else
            StatChip(StatKind.coins, '${item.price}'),
        ],
      ),
    );
  }
}

/// The thing itself, small: a frame around the player's own picture, a piece
/// of the cloth, a moment of the celebration.
class DecorPicture extends ConsumerWidget {
  const DecorPicture({required this.item, required this.height, super.key});

  final Decor item;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final radius = BorderRadius.circular(LammaRadius.sm);
    if (item.frame case final frame?) {
      final user = ref.watch(authControllerProvider).user;
      return SizedBox(
        height: height,
        child: Center(
          child: UserAvatar(
            name: user?.displayName ?? '',
            imageUrl: user?.avatarUrl,
            size: height * 0.68,
            frame: frame,
          ),
        ),
      );
    }
    final painter = switch (item) {
      Decor(:final table?) => TablePainter(table),
      Decor(:final win?) => WinPainter(
        win,
        time: AlwaysStoppedAnimation(win.stillAt),
        count: win == WinDecor.fireworks ? win.count : win.count ~/ 2,
        scale: height / 260,
      ),
      _ => null,
    };
    return ClipRRect(
      borderRadius: radius,
      child: ColoredBox(
        color: item.win == null ? context.colors.surfaceRaised : context.pane(PaneHue.night).top,
        child: CustomPaint(size: Size(double.infinity, height), painter: painter),
      ),
    );
  }
}

/// One decoration, large, with the one thing to do about it: get it, put it
/// on or take it off.
Future<void> showDecorSheet(BuildContext context, Decor item) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  builder: (_) => SafeArea(child: _DecorSheet(itemKey: item.key)),
);

class _DecorSheet extends ConsumerStatefulWidget {
  const _DecorSheet({required this.itemKey});

  final String itemKey;

  @override
  ConsumerState<_DecorSheet> createState() => _DecorSheetState();
}

class _DecorSheetState extends ConsumerState<_DecorSheet> {
  bool _busy = false;

  Future<void> _do(Decor item, {required bool on}) async {
    final shop = ref.read(decorControllerProvider.notifier);
    setState(() => _busy = true);
    try {
      if (item.owned) {
        await shop.wear(item, on: on);
      } else {
        await shop.buy(item);
        // The coins on Home and on the profile are counted again.
        ref.read(progressVersionProvider.notifier).bump();
      }
      if (!mounted) return;
      if (on && item.win != null) WinShow.play(context, item.win!);
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(context, describeError(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final shop = ref.watch(decorControllerProvider).value;
    final item = shop?.items.where((i) => i.key == widget.itemKey).firstOrNull;
    if (shop == null || item == null) return const SizedBox.shrink();
    final on = shop.wearing.has(item);
    final short = item.owned ? 0 : item.price - shop.coins;
    return Padding(
      padding: const EdgeInsets.fromLTRB(LammaSpace.xl, 0, LammaSpace.xl, LammaSpace.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecorPicture(item: item, height: 180),
          const SizedBox(height: LammaSpace.lg),
          Text(
            item.name,
            style: LammaType.displaySm.copyWith(color: c.textPrimary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: LammaSpace.xs),
          Text(
            switch (item.kind) {
              DecorKind.table => l10n.decorTableHint,
              DecorKind.celebration => l10n.decorWinHint,
              _ => l10n.decorFrameHint,
            },
            style: LammaType.bodyMd.copyWith(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: LammaSpace.lg),
          if (short > 0)
            Text(
              l10n.decorShort(short),
              key: const ValueKey('decor-short'),
              style: LammaType.titleMd.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            )
          else
            LammaButton(
              key: const ValueKey('decor-go'),
              label: switch ((item.owned, on)) {
                (false, _) => l10n.decorBuy(item.price),
                (true, false) => l10n.decorWear,
                (true, true) => l10n.decorTakeOff,
              },
              kind: on ? LammaButtonKind.secondary : LammaButtonKind.primary,
              loading: _busy,
              onPressed: _busy ? null : () => unawaited(_do(item, on: !on)),
            ),
          if (item.win case final win?) ...[
            const SizedBox(height: LammaSpace.sm),
            LammaButton(
              label: l10n.decorTry,
              kind: LammaButtonKind.ghost,
              size: LammaButtonSize.md,
              onPressed: () => WinShow.play(context, win),
            ),
          ],
        ],
      ),
    );
  }
}
