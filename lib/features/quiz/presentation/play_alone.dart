import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../play/data/answer_way_controller.dart';
import '../../play/data/play_difficulty_controller.dart';
import '../domain/mode.dart';
import '../domain/quiz_detail.dart';

/// Opens a pack to be played alone, at the level and the answer way the player last used.
/// [picked] is the mode chosen where this was asked for; one that needs other people gives
/// way to the pack's own. The play screen says it when the pack has nothing left to play
/// alone, or is a premium one the player's plan does not open.
void playPackAlone(
  BuildContext context,
  WidgetRef ref,
  String quizId, {
  QuizDetail? detail,
  Mode? picked,
}) {
  final way = ref.read(answerWayControllerProvider);
  unawaited(
    context.push(
      Routes.play(
        quizId,
        detail?.soloMode(picked)?.ref ?? 'classic',
        difficulty: ref.read(playDifficultyControllerProvider).wire,
        answers: detail == null || detail.asksWords ? way.name : null,
      ),
    ),
  );
}

/// The leading play button and the other way to play. Side by side when both labels fit, the
/// second one short and read out in full; stacked, each with its whole label, when they do not
/// (a narrow phone, a large text size).
class PlayPair extends StatelessWidget {
  const PlayPair({
    required this.lead,
    required this.leadIcon,
    required this.onLead,
    required this.second,
    required this.secondFull,
    required this.onSecond,
    super.key,
    this.leadLoading = false,
  });

  final String lead;
  final IconData leadIcon;
  final VoidCallback? onLead;
  final bool leadLoading;
  final String second;
  final String secondFull;
  final VoidCallback? onSecond;

  @override
  Widget build(BuildContext context) {
    final leadButton = LammaButton(
      label: lead,
      icon: Icon(leadIcon),
      loading: leadLoading,
      onPressed: onLead,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final needed =
            LammaButton.widthFor(context, lead, withIcon: true) +
            LammaSpace.sm +
            LammaButton.widthFor(context, second);
        if (needed <= constraints.maxWidth) {
          return Row(
            children: [
              Expanded(child: leadButton),
              const SizedBox(width: LammaSpace.sm),
              Semantics(
                button: true,
                label: secondFull,
                onTap: onSecond,
                excludeSemantics: true,
                child: LammaButton(
                  label: second,
                  kind: LammaButtonKind.secondary,
                  expand: false,
                  onPressed: onSecond,
                ),
              ),
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            leadButton,
            const SizedBox(height: LammaSpace.sm),
            LammaButton(
              label: secondFull,
              kind: LammaButtonKind.secondary,
              size: LammaButtonSize.md,
              onPressed: onSecond,
            ),
          ],
        );
      },
    );
  }
}
