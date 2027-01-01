import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../games/presentation/game_look.dart';
import '../../games/presentation/game_steps.dart';
import '../../home/presentation/widgets/daily_dose.dart' show Countdown;
import '../../play/data/answer_way_controller.dart';
import '../../share/presentation/result_card.dart';
import '../../share/presentation/share_result.dart';
import '../data/dares_repository.dart';
import '../domain/dare.dart';
import 'dare_widgets.dart';

/// Behind the link of a dare: whose score it is and the same round to play, once; then both
/// scores. Whoever sent it sees who answered.
class DareScreen extends ConsumerWidget {
  const DareScreen({required this.code, super.key});

  final String code;

  Future<void> _play(BuildContext context, WidgetRef ref, Dare dare) async {
    if (!await ensureGuestName(context, ref) || !context.mounted) return;
    ref.read(analyticsProvider).track('dare_play', props: {'board': dare.quiz == null});
    final quiz = dare.quiz;
    await context.push(
      quiz == null
          ? Routes.gamePlay(dare.gameKey!, dare: code)
          : Routes.play(
              quiz.id,
              dare.mode?.id ?? dare.mode?.slug ?? 'classic',
              difficulty: dare.difficulty,
              answers: ref.read(answerWayControllerProvider).name,
              dare: code,
            ),
    );
    ref
      ..invalidate(dareProvider(code))
      ..invalidate(myDaresProvider);
  }

  /// The same game or quiz, a round of one's own.
  void _own(BuildContext context, Dare dare) {
    final game = dare.game;
    final quiz = dare.quiz;
    if (game == null && quiz == null) {
      context.go(Routes.home);
    } else {
      unawaited(context.push(game != null ? Routes.game(game.wire) : Routes.quiz(quiz!.id)));
    }
  }

  void _sendAgain(BuildContext context, Dare dare) => unawaited(
    showShareResult(
      context,
      share: BoardShare(
        title: dare.title(context.l10n),
        emoji: dare.game?.emoji ?? dareEmoji,
        score: dare.score,
        line: context.l10n.dareRight(dare.correct, dare.total),
      ),
      link: () async => dare.link,
      words: context.l10n.dareWords,
      send: context.l10n.dareSend,
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(dareProvider(code));
    final dare = async.value;
    return LammaScaffold(
      ambient: true,
      appBar: LammaAppBar(title: l10n.dareTitle),
      body: dare == null
          ? Center(
              child: async.hasError
                  ? EmptyState(
                      mood: MascotMood.sad,
                      title: describeError(context, async.error!),
                      actionLabel: l10n.retry,
                      onAction: () => ref.invalidate(dareProvider(code)),
                    )
                  : const Mascot(size: 120, mood: MascotMood.thinking),
            )
          : RefreshIndicator(
              onRefresh: () => ref.refresh(dareProvider(code).future),
              child: ListView(
                padding: const EdgeInsets.all(LammaSpace.gutter),
                children: [
                  if (dare.myAnswer != null)
                    DareSides(dare: dare)
                  else
                    _Hero(dare: dare, onPlay: () => unawaited(_play(context, ref, dare))),
                  if (dare.canPlay) ...[
                    const SizedBox(height: LammaSpace.lg),
                    if (dare.game case final game?)
                      GameSteps(game: game, roundSize: dare.total)
                    else
                      StepsCard(
                        title: l10n.howToPlay,
                        steps: [
                          (emoji: '🎯', text: l10n.dareStep1),
                          (emoji: '⏳', text: l10n.dareStep2),
                          (emoji: '🏆', text: l10n.dareStep3),
                        ],
                      ),
                  ],
                  if (dare.mine && !dare.over) ...[
                    const SizedBox(height: LammaSpace.md),
                    LammaButton(
                      label: l10n.dareSend,
                      icon: const Icon(LammaIcons.share),
                      onPressed: () => _sendAgain(context, dare),
                    ),
                  ],
                  if (dare.mine || dare.myAnswer != null) ...[
                    const SizedBox(height: LammaSpace.lg),
                    _Answers(dare: dare),
                  ],
                  if (!dare.canPlay && !(dare.mine && !dare.over)) ...[
                    const SizedBox(height: LammaSpace.lg),
                    LammaButton(
                      label: l10n.dareOwnRound,
                      kind: dare.myAnswer == null
                          ? LammaButtonKind.primary
                          : LammaButtonKind.secondary,
                      onPressed: () => _own(context, dare),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

/// Whose score it is, on what, and how long is left.
class _Hero extends StatelessWidget {
  const _Hero({required this.dare, required this.onPlay});

  final Dare dare;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pane = context.pane(dare.hue);
    final body = LammaType.bodyMd.copyWith(color: pane.onMuted);
    return GlassPane(
      hue: dare.hue,
      hero: true,
      radius: LammaRadius.xl,
      glowAt: const Alignment(0, -0.3),
      padding: const EdgeInsets.all(LammaSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: UserAvatar(name: dare.from.name, imageUrl: dare.from.avatarUrl, size: 72),
          ),
          const SizedBox(height: LammaSpace.sm),
          Text(
            dare.mine ? l10n.dareYours : l10n.dareFrom(dare.from.name),
            style: LammaType.displaySm.copyWith(color: pane.on),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: LammaSpace.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              LammaEmoji(dare.game?.emoji ?? dareEmoji, size: LammaIconSize.xl),
              const SizedBox(width: LammaSpace.sm),
              Flexible(
                child: Text(
                  dare.title(l10n),
                  style: LammaType.titleLg.copyWith(color: pane.on),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
          const SizedBox(height: LammaSpace.md),
          Text(
            '${dare.score}',
            style: LammaType.displayXl.copyWith(color: pane.glow),
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
          ),
          Text(l10n.dareRight(dare.correct, dare.total), style: body, textAlign: TextAlign.center),
          if (dare.canPlay) ...[
            const SizedBox(height: LammaSpace.lg),
            LammaButton(
              key: const ValueKey('play-dare'),
              label: l10n.darePlay,
              icon: const Icon(LammaIcons.play),
              kind: LammaButtonKind.accent,
              onPressed: onPlay,
            ),
          ],
          const SizedBox(height: LammaSpace.md),
          if (dare.over || dare.unknownGame)
            Text(
              dare.over ? l10n.dareOver : l10n.dareNeedsUpdate,
              style: body,
              textAlign: TextAlign.center,
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(l10n.dareLeft, style: body),
                const SizedBox(width: LammaSpace.sm),
                Countdown(
                  until: dare.expiresAt.toUtc(),
                  style: LammaType.statMd.copyWith(color: pane.on),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Everyone who took it, the best first.
class _Answers extends ConsumerWidget {
  const _Answers({required this.dare});

  final Dare dare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final myId = ref.watch(authControllerProvider.select((s) => s.user?.id));
    if (dare.answers.isEmpty) {
      return Text(
        dare.over ? l10n.dareNobodyEver : l10n.dareNobody,
        style: LammaType.bodyMd.copyWith(color: c.textSecondary),
        textAlign: TextAlign.center,
      );
    }
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.dareWho, style: LammaType.titleLg.copyWith(color: c.textPrimary)),
          for (final a in dare.answers) ...[
            const SizedBox(height: LammaSpace.sm),
            Row(
              children: [
                UserAvatar(name: a.user?.name ?? '', imageUrl: a.user?.avatarUrl, size: 32),
                const SizedBox(width: LammaSpace.sm),
                Expanded(
                  child: Text(
                    a.user?.name ?? '',
                    style: LammaType.titleMd.copyWith(
                      color: a.user?.id == myId ? c.saffronText : c.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (a.outcome != DareOutcome.kept) ...[
                  LammaEmoji(a.outcome == DareOutcome.beaten ? '🏆' : '🤝', size: LammaIconSize.md),
                  const SizedBox(width: LammaSpace.sm),
                ],
                Text(
                  '${a.score}',
                  style: LammaType.statLg.copyWith(color: c.textPrimary),
                  textDirection: TextDirection.ltr,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
