import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/games_repository.dart';
import '../domain/game.dart';
import 'game_look.dart';

/// The card of one game, for either side of Home. It opens the game's own page, which says
/// how it is played before anything starts.
class GameCard extends ConsumerWidget {
  const GameCard({required this.game, super.key, this.tile = false});

  final GameKey game;

  /// Half a row wide.
  final bool tile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return FeatureCard(
      key: ValueKey('game-${game.wire}'),
      emoji: game.emoji,
      hue: game.hue,
      title: game.title(l10n),
      subtitle: game.line(l10n),
      tile: tile,
      onTap: () {
        ref.read(analyticsProvider).track('game_open', props: {'game': game.wire});
        unawaited(context.push(Routes.game(game.wire)));
      },
    );
  }
}

/// Cards two to a row, or one under another where the words need the width.
class GameGrid extends StatelessWidget {
  const GameGrid({required this.cards, super.key});

  /// Each builds its card as a tile or as a full row.
  final List<Widget Function(bool tile)> cards;

  /// Above this text size two tiles side by side have no room for their words.
  static const double _tilesUpToScale = 1.3;

  @override
  Widget build(BuildContext context) {
    final tiles =
        cards.length > 1 &&
        MediaQuery.textScalerOf(context).scale(1) <= _tilesUpToScale &&
        MediaQuery.sizeOf(context).width >= 340;
    const gap = SizedBox(height: LammaSpace.md, width: LammaSpace.md);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!tiles)
          for (final (i, card) in cards.indexed) ...[if (i > 0) gap, card(false)]
        else
          for (var i = 0; i < cards.length; i += 2) ...[
            if (i > 0) gap,
            // The odd one out takes the whole row.
            if (i + 1 == cards.length)
              cards[i](false)
            else
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: cards[i](true)),
                    gap,
                    Expanded(child: cards[i + 1](true)),
                  ],
                ),
              ),
          ],
      ],
    );
  }
}

/// The games a player can play alone, on the solo side of Home; nothing while there are none.
class SoloGamesSection extends ConsumerWidget {
  const SoloGamesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final games = [
      for (final e in ref.watch(gamesProvider).value ?? const <GameEntry>[])
        if (e.solo) ?e.game,
    ];
    if (games.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: context.l10n.pictureGames),
        const SizedBox(height: LammaSpace.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
          child: GameGrid(
            cards: [for (final g in games) (tile) => GameCard(game: g, tile: tile)],
          ),
        ),
      ],
    );
  }
}
