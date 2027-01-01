import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../boards/domain/board_models.dart';
import '../domain/game.dart';
import 'game_look.dart';

/// How a game is played: a picture and a line for each step, then how long a round is.
class GameSteps extends StatelessWidget {
  const GameSteps({
    required this.game,
    required this.roundSize,
    super.key,
    this.room = false,
    this.length = BoardLength.normal,
    this.sayLength = true,
  });

  final GameKey game;
  final int roundSize;
  final bool room;

  /// A board game in a room: how long the host set it to be.
  final BoardLength length;

  /// False where the length is picked on the same screen, with the same words under it.
  final bool sayLength;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return StepsCard(
      title: l10n.howToPlay,
      steps: game.steps(l10n, room: room),
      lasts: sayLength ? game.lasts(l10n, roundSize: roundSize, room: room, length: length) : null,
    );
  }
}

/// A title, a picture and a line for each step, and how long it all takes.
class StepsCard extends StatelessWidget {
  const StepsCard({required this.title, required this.steps, super.key, this.lasts});

  final String title;
  final List<({String emoji, String text})> steps;
  final String? lasts;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: LammaType.titleLg.copyWith(color: c.textPrimary)),
          for (final step in steps)
            Padding(
              padding: const EdgeInsets.only(top: LammaSpace.md),
              child: Row(
                children: [
                  LammaEmoji(step.emoji, size: 32),
                  const SizedBox(width: LammaSpace.md),
                  Expanded(
                    child: Text(step.text, style: LammaType.bodyLg.copyWith(color: c.textPrimary)),
                  ),
                ],
              ),
            ),
          if (lasts != null) ...[
            const SizedBox(height: LammaSpace.md),
            Divider(height: 1, thickness: 1, color: c.hairline),
            const SizedBox(height: LammaSpace.md),
            Row(
              children: [
                Icon(LammaIcons.timer, size: LammaIconSize.sm, color: c.textSecondary),
                const SizedBox(width: LammaSpace.sm),
                Expanded(
                  child: Text(lasts!, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// At the top of the lobby of a room made for a game: which game it is, and for the host a
/// way to play something else.
class GameLobbyHeader extends StatelessWidget {
  const GameLobbyHeader({required this.game, super.key, this.onChange});

  final GameKey game;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.lg),
      child: Row(
        children: [
          LammaEmoji(game.emoji, size: 44),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(game.title(l10n), style: LammaType.displaySm.copyWith(color: c.textPrimary)),
                Text(game.line(l10n), style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
              ],
            ),
          ),
          if (onChange != null) ...[
            const SizedBox(width: LammaSpace.sm),
            TextButton(onPressed: onChange, child: Text(l10n.changeQuiz)),
          ],
        ],
      ),
    );
  }
}
