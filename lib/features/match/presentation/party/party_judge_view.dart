import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/audio/haptics_service.dart';
import '../../../../shared/audio/sfx_service.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../data/match_controller.dart';
import '../../domain/match_models.dart';
import '../match_widgets.dart';
import 'party_format.dart';
import 'party_parts.dart';
import 'wager_grid.dart';

/// REVEAL: the answer on the lit pane, then every player's answer with its
/// verdict. The host can change any verdict before moving on.
class PartyJudgeView extends ConsumerStatefulWidget {
  const PartyJudgeView({required this.matchId, required this.direction, super.key});

  /// How long "And the answer is…" stays before the answer.
  static const Duration suspense = Duration(milliseconds: 1400);

  final String matchId;
  final TextDirection direction;

  @override
  ConsumerState<PartyJudgeView> createState() => _PartyJudgeViewState();
}

class _PartyJudgeViewState extends ConsumerState<PartyJudgeView> {
  bool? _shown;
  Timer? _beat;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_shown != null) return;
    final provider = matchControllerProvider(widget.matchId);
    final m = ref.read(provider);
    // The moment of suspense is for a reveal that arrives live: the phase
    // opens this screen a moment before the answer comes. A screen rebuilt
    // after a reconnect, or with motion reduced, shows the answer at once.
    final live = m.reveal == null || m.revealFresh;
    _shown = !(live && context.motion.decor);
    if (_shown == false) {
      if (m.reveal != null) {
        _startBeat();
      } else {
        ref.listenManual(provider.select((s) => s.reveal != null), (_, here) {
          if (here) _startBeat();
        });
      }
    }
  }

  void _startBeat() {
    _beat ??= Timer(PartyJudgeView.suspense, () {
      if (!mounted) return;
      // The reveal sound waits for the answer itself, not the phase change.
      ref.read(sfxServiceProvider).play(Sfx.reveal);
      ref.read(hapticsProvider).tap();
      setState(() => _shown = true);
    });
  }

  @override
  void dispose() {
    _beat?.cancel();
    super.dispose();
  }

  Future<void> _judge(String userId, bool isCorrect) async {
    final err = await ref
        .read(matchControllerProvider(widget.matchId).notifier)
        .overrideVerdict(userId, isCorrect);
    if (err != null && mounted) showToastShort(context, err.message);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = ref.watch(matchControllerProvider(widget.matchId));
    final shown = _shown ?? true;
    final item = m.item;
    final reveal = m.reveal;
    final level = item?.item.difficulty?.wire ?? item?.difficulty ?? m.finale?.difficulty;
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        if (item != null) ...[
          PartyQuestionCard(
            item: item,
            total: m.itemCount,
            direction: widget.direction,
            compact: true,
            finale: m.isFinaleItem,
          ),
          const SizedBox(height: LammaSpace.md),
        ],
        _AnswerPane(
          shown: shown,
          answer: revealText(item, reveal),
          direction: widget.direction,
          level: m.isFinaleItem || item?.item.difficulty != null
              ? l10n.levelOf(difficultyLabel(l10n, level))
              : null,
          explanation: reveal?.explanation,
        ),
        const SizedBox(height: LammaSpace.md),
        PartyCard(
          title: l10n.playersTitle,
          onHelp: m.isHost
              ? () => showPartyHelp(context, title: l10n.judgeHelpTitle, body: l10n.judgeHelpBody)
              : null,
          children: [
            for (final (i, s) in m.standings.indexed)
              if (reveal?.forUser(s.userId) case final row?)
                _corrected(
                  m,
                  s.userId,
                  _VerdictRow(
                    key: ValueKey('verdict-${s.userId}'),
                    order: i,
                    standing: s,
                    row: row,
                    answer: describeAnswer(item, row.payload),
                    shown: shown,
                    mine: s.userId == m.me,
                    host: s.userId == m.hostUserId,
                    leftApp: m.leftApp.contains(s.userId),
                    // A row with no answer has nothing stored to judge; outside
                    // the table flow the host's own row is not theirs to judge.
                    onJudge:
                        shown && m.isHost && row.payload != null && (m.isTable || s.userId != m.me)
                        ? (v) => _judge(s.userId, v)
                        : null,
                  ),
                ),
          ],
        ),
      ],
    );
  }

  Widget _corrected(LiveMatchState m, String userId, Widget child) =>
      m.lastCorrectedUserId == userId && m.correctionSeq > 0
      ? PopIn(key: ValueKey('pop-$userId-${m.correctionSeq}'), child: child)
      : child;
}

/// The screen's one lit pane: a beat of suspense, then the answer.
class _AnswerPane extends StatelessWidget {
  const _AnswerPane({
    required this.shown,
    required this.answer,
    required this.direction,
    required this.level,
    required this.explanation,
  });

  final bool shown;
  final String answer;
  final TextDirection direction;
  final String? level;
  final String? explanation;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(PaneHue.night);
    final l10n = context.l10n;
    return GlassPane(
      hue: PaneHue.night,
      hero: true,
      glowAt: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.xl),
      child: AnimatedSize(
        duration: context.motion.structure ? Motion.enter : Duration.zero,
        curve: Motion.standard,
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: double.infinity,
          child: AnimatedSwitcher(
            duration: context.motion.structure ? Motion.enter : Duration.zero,
            // Until the answer is in there is nothing to show but the wait for it.
            child: shown && answer.isNotEmpty
                ? Column(
                    key: const ValueKey('answer'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      EmojiText(
                        answer,
                        style: LammaType.displayMd.copyWith(color: pane.on),
                        textAlign: TextAlign.center,
                        textDirection: direction,
                      ),
                      if (level != null) ...[
                        const SizedBox(height: LammaSpace.xs),
                        Text(
                          level!,
                          style: LammaType.labelLg.copyWith(color: pane.onMuted),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      if (explanation != null && explanation!.isNotEmpty) ...[
                        const SizedBox(height: LammaSpace.sm),
                        Text(
                          explanation!,
                          style: LammaType.bodyMd.copyWith(color: pane.onMuted),
                          textAlign: TextAlign.center,
                          textDirection: direction,
                        ),
                      ],
                    ],
                  )
                : Text(
                    l10n.andTheAnswerIs,
                    key: const ValueKey('suspense'),
                    style: LammaType.displaySm.copyWith(color: pane.on),
                    textAlign: TextAlign.center,
                  ),
          ),
        ),
      ),
    );
  }
}

class _VerdictRow extends StatefulWidget {
  const _VerdictRow({
    required this.order,
    required this.standing,
    required this.row,
    required this.answer,
    required this.shown,
    required this.mine,
    required this.host,
    required this.onJudge,
    this.leftApp = false,
    super.key,
  });

  /// The row's place in the list: verdicts land one row after another.
  final int order;
  final Standing standing;
  final PlayerReveal row;

  /// Null when the player sent nothing.
  final String? answer;

  /// Verdicts stay hidden through the suspense.
  final bool shown;
  final bool mine;
  final bool host;
  final ValueChanged<bool>? onJudge;

  /// Left the app while the question was open: shown so the host can judge.
  final bool leftApp;

  @override
  State<_VerdictRow> createState() => _VerdictRowState();
}

class _VerdictRowState extends State<_VerdictRow> {
  static const Duration _step = Duration(milliseconds: 70);

  /// The verdict is on this row; it follows [_VerdictRow.shown] after the
  /// row's turn in the stagger.
  late bool _landed = widget.shown;
  bool _pop = false;
  Timer? _turn;

  @override
  void didUpdateWidget(_VerdictRow old) {
    super.didUpdateWidget(old);
    if (widget.shown == _landed) return;
    _turn?.cancel();
    if (!widget.shown || !context.motion.decor) {
      _landed = widget.shown;
      return;
    }
    _turn = Timer(_step * widget.order, () {
      if (!mounted) return;
      setState(() {
        _landed = true;
        _pop = true;
      });
    });
  }

  @override
  void dispose() {
    _turn?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final standing = widget.standing;
    final row = widget.row;
    final answer = widget.answer;
    final onJudge = widget.onJudge;
    final shown = _landed;
    final silent = answer == null;
    final judged = shown && !silent;
    final tone = !judged ? c.textPrimary : (row.isCorrect ? c.correct : c.wrong);
    return RepaintBoundary(
      child: PartyRow(
        mine: widget.mine,
        tint: judged ? (row.isCorrect ? c.correctSoft : c.wrongSoft) : null,
        children: [
          PlayerFace(name: standing.name, avatarUrl: standing.avatarUrl, host: widget.host),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  standing.name,
                  style: LammaType.labelMd.copyWith(color: c.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                EmojiText(
                  answer ?? l10n.noAnswer,
                  style: LammaType.titleMd.copyWith(color: silent ? c.textMuted : tone),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (widget.leftApp) const LeftAppMark(),
              ],
            ),
          ),
          const SizedBox(width: LammaSpace.sm),
          if (onJudge != null)
            VerdictSwitch(correct: row.isCorrect, onChanged: onJudge)
          else if (judged)
            _popped(
              Icon(row.isCorrect ? LammaIcons.checkCircle : LammaIcons.cancelCircle, color: tone),
            )
          else
            ValueBadge(value: row.wager, forfeit: shown && silent),
        ],
      ),
    );
  }

  Widget _popped(Widget icon) => _pop ? PopIn(child: icon) : icon;
}

/// The host's call on one answer: wrong on the left, right on the right, in
/// every locale, like the marks themselves.
class VerdictSwitch extends StatelessWidget {
  const VerdictSwitch({required this.correct, required this.onChanged, super.key});

  final bool correct;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    Widget side({required bool value}) {
      final active = correct == value;
      final fill = value ? c.correct : c.wrong;
      final ink = value ? c.onCorrect : c.onWrong;
      return Squishy(
        onTap: active ? null : () => onChanged(value),
        enabled: !active,
        semanticLabel: value ? l10n.markCorrect : l10n.markWrong,
        child: Container(
          width: 44,
          height: 38,
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: active ? fill : Colors.transparent,
            shape: const StadiumBorder(),
          ),
          child: Icon(
            value ? LammaIcons.check : LammaIcons.close,
            size: LammaIconSize.md,
            color: active ? ink : c.textMuted,
          ),
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: ShapeDecoration(
          color: c.surface,
          shape: StadiumBorder(side: BorderSide(color: c.outlineStrong)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [side(value: false), side(value: true)],
        ),
      ),
    );
  }
}
