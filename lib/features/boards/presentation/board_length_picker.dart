import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../games/domain/game.dart';
import '../../games/presentation/game_look.dart';
import '../../rooms/presentation/party_options.dart';
import '../domain/board_models.dart';

/// The one thing a host sets for a game with no quiz: how long it goes on, and what that means.
class BoardLengthPicker extends StatelessWidget {
  const BoardLengthPicker({
    required this.game,
    required this.board,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final GameKey game;
  final BoardKind board;
  final BoardLength value;
  final ValueChanged<BoardLength> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PartyOption(
      title: l10n.boardLength,
      note: value.says(l10n, game),
      child: PartySegments<BoardLength>(
        values: BoardLength.values,
        selected: value,
        label: (l) => l.label(l10n),
        onChanged: onChanged,
      ),
    );
  }
}
