import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show PartyFlow, applyDifficulty;

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/domain/mode.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../quiz/domain/quiz_detail.dart';
import '../../quiz/presentation/mode_explainer.dart';
import '../../quiz/presentation/quiz_detail_screen.dart' show ModeChip;
import '../domain/room_models.dart';
import 'party_options.dart';

/// The settings a room is created with for a party played around a table:
/// the host answers too and paces every step.
Map<String, dynamic> tablePartySettings() => {
  'nextPartyFlow': PartyFlow.table.wire,
  'nextHostPlays': true,
};

/// What a room's game becomes when its host picks [mode]: a party is always played around
/// the table in this app, and a mode with a clock for each question gets the host's
/// seconds, never a number of its own.
Map<String, dynamic> modePatch(Mode mode, RoomSettings? current) => {
  'nextModeId': mode.ref,
  if (mode.isParty) ...tablePartySettings(),
  if (mode.timesQuestions) 'nextItemSeconds': current?.nextItemSeconds ?? ItemSecondsOption.initial,
  // A Bingo card is dealt from the whole quiz.
  if (mode.parsed.bingo.enabled) 'nextItemCount': null,
};

/// What a room's game becomes when its host picks [card], out of the [modes] it is played
/// in: the mode stays when the new pack has it, else a party; a count the pack cannot fill
/// plays it whole.
Map<String, dynamic> packPatch(QuizCard card, List<Mode> modes, RoomSettings? current) {
  final mode = modeIn(modes, current?.nextModeId);
  return {
    'nextQuizId': card.id,
    'nextItemCount': ItemCountOption.within(
      current?.nextItemCount ?? ItemCountOption.initial(card.itemCount),
      card.itemCount,
    ),
    if (mode != null) ...modePatch(mode, current),
  };
}

/// [ref] among [modes], else a party, else the first there is.
Mode? modeIn(List<Mode> modes, String? ref) =>
    modes.where((m) => m.ref == ref || m.id == ref).firstOrNull ??
    modes.where((m) => m.isParty).firstOrNull ??
    modes.firstOrNull;

/// How the picked mode is played in a room, with the level and the seconds the host chose.
class RoomModeExplainer extends StatelessWidget {
  const RoomModeExplainer({required this.mode, required this.settings, super.key});

  final Mode mode;
  final RoomSettings settings;

  @override
  Widget build(BuildContext context) {
    final level = mode.isParty ? null : settings.difficulty.level;
    final rules = level == null ? mode.parsed : applyDifficulty(mode.parsed, level);
    return ModeExplainer(
      mode: mode,
      live: true,
      rules: rules.withItemSeconds(settings.nextItemSeconds),
    );
  }
}

/// How the next game is played, as its host picks it right under the pack: the mode and
/// what it means, then how long the game is and how it is answered. The screen a room is
/// made on and its lobby show the same choices; [onPatch] takes a change to the room's
/// settings.
class GameSetup extends ConsumerWidget {
  const GameSetup({required this.detail, required this.settings, required this.onPatch, super.key});

  final QuizDetail detail;
  final RoomSettings settings;
  final ValueChanged<Map<String, dynamic>> onPatch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = detail.card;
    final modeRef = settings.nextModeId;
    final modes = ref.watch(roomModesProvider(format: card.format.wire)).value ?? const <Mode>[];
    final mode =
        modes.where((m) => m.ref == modeRef || m.id == modeRef).firstOrNull ??
        (modeRef == null ? null : ref.watch(modeByRefProvider(modeRef)).value);
    final party = mode?.isParty ?? modeRef == 'party';
    final bingo = mode?.parsed.bingo.enabled ?? false;
    const gap = SizedBox(height: LammaSpace.lg);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (modes.length > 1) ...[
          PartyOption(
            title: context.l10n.gameMode,
            child: _ModeRail(
              modes: modes,
              selected: modeRef,
              onSelect: (m) => onPatch(modePatch(m, settings)),
            ),
          ),
          const SizedBox(height: LammaSpace.sm),
        ],
        if (mode != null) ...[RoomModeExplainer(mode: mode, settings: settings), gap],
        // Every square of a Bingo card is on it from the start.
        if (!bingo) ...[
          ItemCountOption(
            quizItems: card.itemCount,
            selected: settings.nextItemCount,
            onChanged: (n) => onPatch({'nextItemCount': ItemCountOption.within(n, card.itemCount)}),
          ),
          gap,
        ],
        if (party || (mode?.timesQuestions ?? false)) ...[
          ItemSecondsOption(
            selected: settings.nextItemSeconds ?? ItemSecondsOption.initial,
            onChanged: (v) => onPatch({'nextItemSeconds': v}),
          ),
          gap,
        ],
        // A party's timer is the host's own number, so it has no level.
        if (!party) ...[
          DifficultyPicker(
            value: settings.difficulty,
            onChanged: (d) => onPatch({'nextDifficulty': d.wire}),
          ),
          gap,
        ],
        if (detail.asksWords && !bingo) ...[
          AnswerWayOption(
            selected: settings.answerWay,
            onChanged: (w) => onPatch({'nextAnswerWay': w.name}),
          ),
          gap,
        ],
      ],
    );
  }
}

/// The modes side by side, scrolled to the picked one when it opens.
class _ModeRail extends StatefulWidget {
  const _ModeRail({required this.modes, required this.selected, required this.onSelect});

  final List<Mode> modes;
  final String? selected;
  final ValueChanged<Mode> onSelect;

  @override
  State<_ModeRail> createState() => _ModeRailState();
}

class _ModeRailState extends State<_ModeRail> {
  final _open = GlobalKey();

  /// The mode the rail opens on; the key stays with it when another is picked.
  late final String? _openRef = widget.selected;

  bool _isPicked(Mode m) => widget.selected == m.ref || widget.selected == m.id;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _open.currentContext;
      if (chip != null && chip.mounted) {
        // Only the rail moves: the page under it stays where the host is reading.
        final rail = Scrollable.of(chip).position;
        rail.ensureVisible(chip.findRenderObject()!, alignment: 0.5);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // A title and two lines of rules, so the rail grows with the reader's text size.
    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(72) + 20,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: LammaSpace.sm,
          children: [
            for (final mode in widget.modes)
              KeyedSubtree(
                key: mode.ref == _openRef || mode.id == _openRef ? _open : ValueKey(mode.id),
                child: ModeChip(
                  mode: mode,
                  selected: _isPicked(mode),
                  onTap: () => widget.onSelect(mode),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
