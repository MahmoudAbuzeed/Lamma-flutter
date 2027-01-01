import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../games/presentation/game_look.dart';
import '../../share/presentation/result_card.dart';
import '../../share/presentation/share_result.dart';
import '../data/dares_repository.dart';
import '../domain/dare.dart';

/// The art of a dare, wherever one is named.
const String dareEmoji = '😎';

extension DareLook on Dare {
  /// The name of what it is played on.
  String title(L10n l10n) => game?.title(l10n) ?? quiz?.title ?? '';

  PaneHue get hue => game?.hue ?? PaneHue.night;
}

/// Under a finished round: sends it to a friend to beat. [share] is the picture that goes with
/// the link, and [playId] the play the round is taken from.
class SendDareCard extends ConsumerStatefulWidget {
  const SendDareCard({required this.playId, required this.board, required this.share, super.key});

  final String playId;

  /// A game with no quiz.
  final bool board;
  final ResultShare Function() share;

  @override
  ConsumerState<SendDareCard> createState() => _SendDareCardState();
}

class _SendDareCardState extends ConsumerState<SendDareCard> {
  bool _busy = false;

  /// A dare is opened by someone who has to know whose score it is, so a guest still on the
  /// name the server made is asked for one first.
  Future<void> _send() async {
    if (_busy || !await ensureGuestName(context, ref) || !mounted) return;
    setState(() => _busy = true);
    try {
      final dare = await ref
          .read(daresRepositoryProvider)
          .create(widget.playId, board: widget.board);
      if (!mounted) return;
      ref
        ..invalidate(myDaresProvider)
        ..read(analyticsProvider).track('dare_send', props: {'board': widget.board});
      unawaited(
        showShareResult(
          context,
          share: widget.share(),
          link: () async => dare.link,
          words: context.l10n.dareWords,
          send: context.l10n.dareSend,
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const LammaEmoji(dareEmoji, size: 40),
              const SizedBox(width: LammaSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.dareAsk, style: LammaType.titleLg.copyWith(color: c.textPrimary)),
                    Text(
                      l10n.dareAskLine,
                      style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: LammaSpace.md),
          LammaButton(
            key: const ValueKey('send-dare'),
            label: l10n.dareSend,
            icon: const Icon(LammaIcons.share),
            size: LammaButtonSize.md,
            loading: _busy,
            onPressed: _busy ? null : _send,
          ),
        ],
      ),
    );
  }
}

/// Under a finished round: a dare to send when the server lets this one be dared with, else the
/// picture alone.
class SendRound extends ConsumerWidget {
  const SendRound({
    required this.playId,
    required this.board,
    required this.canDare,
    required this.share,
    super.key,
    this.link,
  });

  final String? playId;
  final bool board;
  final bool canDare;
  final ResultShare Function() share;

  /// What goes with the picture when it is no dare.
  final Future<String?> Function()? link;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = playId;
    if (canDare && id != null && ref.watch(flagProvider(FlagKeys.scoreDares))) {
      return SendDareCard(playId: id, board: board, share: share);
    }
    return ShareResultButton(
      onPressed: () => unawaited(showShareResult(context, share: share(), link: link)),
    );
  }
}

/// The two scores side by side: the one who sent the dare, and the one who took it.
class DareSides extends StatelessWidget {
  const DareSides({required this.dare, super.key});

  final Dare dare;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final own = dare.myAnswer;
    if (own == null) return const SizedBox.shrink();
    final (emoji, line, color) = switch (own.outcome) {
      DareOutcome.beaten => ('🏆', l10n.dareWon(dare.from.name), c.correct),
      DareOutcome.kept => (dareEmoji, l10n.dareLost(dare.from.name), c.textPrimary),
      DareOutcome.tied => ('🤝', l10n.dareTied, c.textPrimary),
    };
    Widget side(String name, int score, {required bool best}) => Expanded(
      child: Column(
        children: [
          Text(
            name,
            style: LammaType.titleMd.copyWith(color: c.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          CountUp(
            value: score,
            style: LammaType.displayLg.copyWith(color: best ? c.correct : c.textPrimary),
          ),
        ],
      ),
    );
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.lg),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              LammaEmoji(emoji, size: LammaIconSize.xl),
              const SizedBox(width: LammaSpace.sm),
              Flexible(
                child: Text(
                  line,
                  style: LammaType.titleLg.copyWith(color: color),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
          const SizedBox(height: LammaSpace.md),
          Row(
            children: [
              side(l10n.you, own.score, best: own.outcome == DareOutcome.beaten),
              Container(width: 1, height: 48, color: c.hairline),
              side(dare.from.name, dare.score, best: own.outcome == DareOutcome.kept),
            ],
          ),
        ],
      ),
    );
  }
}

/// On the results of a dare's own round: how it ended, as the server has it.
class DareOutcomeCard extends ConsumerWidget {
  const DareOutcomeCard({required this.code, super.key});

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dare = ref.watch(dareProvider(code)).value;
    return dare?.myAnswer == null ? const SizedBox.shrink() : DareSides(dare: dare!);
  }
}

/// On Home while there is a dare from this week to look at.
class DaresCard extends ConsumerWidget {
  const DaresCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dares = ref.watch(myDaresProvider).value ?? const <Dare>[];
    if (dares.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    final l10n = context.l10n;
    final answers = dares.where((d) => d.mine).fold(0, (sum, d) => sum + d.answers.length);
    return GlowCard(
      key: const ValueKey('dares-entry'),
      onTap: () => unawaited(context.push(Routes.dares)),
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
      child: Row(
        children: [
          const LammaEmoji(dareEmoji, size: 32),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.daresTitle, style: LammaType.titleMd.copyWith(color: c.textPrimary)),
                if (answers > 0)
                  Text(
                    l10n.daresAnswered(answers),
                    style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                  ),
              ],
            ),
          ),
          Icon(LammaIcons.chevronEnd, size: LammaIconSize.sm, color: c.textSecondary),
        ],
      ),
    );
  }
}
