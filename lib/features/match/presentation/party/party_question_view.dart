import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/audio/haptics_service.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../play/domain/answer_payload.dart';
import '../../data/match_controller.dart';
import '../live_answer_input.dart';
import '../match_widgets.dart';
import 'party_finale_views.dart';
import 'party_parts.dart';
import 'wager_grid.dart';

/// The open question for a player who has not sent yet: the question, the
/// answer and the value to play it for, sent together with one button.
///
/// The answer being typed lives in this widget only; nothing outside it
/// rebuilds on a keystroke.
class PartyQuestionView extends ConsumerStatefulWidget {
  const PartyQuestionView({required this.matchId, required this.direction, super.key});

  final String matchId;
  final TextDirection direction;

  @override
  ConsumerState<PartyQuestionView> createState() => _PartyQuestionViewState();
}

class _PartyQuestionViewState extends ConsumerState<PartyQuestionView> {
  final _draft = ValueNotifier<AnswerPayload?>(null);

  /// The answer field has the keyboard. The scaffold hides the keyboard's
  /// inset from its body, so focus is what moves the grid above Send, where
  /// the keyboard cannot cover it.
  bool _typing = false;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final provider = matchControllerProvider(widget.matchId);
    final m = ref.read(provider);
    final draft = _draft.value;
    final value = m.isFinaleItem ? null : m.draftPick;
    if (draft == null || (!m.isFinaleItem && value == null) || !m.canAnswer) return;
    final l10n = context.l10n;
    FocusManager.instance.primaryFocus?.unfocus();
    final status = await ref.read(provider.notifier).answer(draft, wager: value);
    if (!mounted) return;
    switch (status) {
      case 'accepted' || 'dup':
        ref.read(hapticsProvider).correct();
      case 'bad_wager':
        ref.read(hapticsProvider).wrong();
        showToastShort(context, l10n.wagerSpent);
      case 'late' || 'wrong_phase':
        ref.read(hapticsProvider).wrong();
        showToastShort(context, l10n.timeUp);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = matchControllerProvider(widget.matchId);
    final q = ref.watch(
      provider.select(
        (s) => (
          item: s.item,
          total: s.itemCount,
          finale: s.isFinaleItem,
          chosen: s.draftPick,
          used: s.picksUsed,
          outcomes: s.pickOutcomes,
          sending: s.answerStatus == 'sending',
          bet: s.finaleBet ?? (s.me == null ? null : s.finale?.stakeOf(s.me!)),
          level: s.item?.difficulty ?? s.finale?.difficulty,
          typing: s.typedAnswers,
        ),
      ),
    );
    final item = q.item;
    if (item == null) return const Center(child: CircularProgressIndicator());
    // One value left is no choice: it rides on this answer without a tap.
    final free = [
      for (var v = 1; v <= q.total; v++)
        if (!q.used.contains(v)) v,
    ];
    if (!q.finale && q.chosen == null && free.length == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(provider.notifier).choosePick(free.single);
      });
    }
    final grid = WagerGrid(
      count: q.total,
      used: q.used,
      outcomes: q.outcomes,
      chosen: q.chosen,
      enabled: !q.sending,
      onPick: ref.read(provider.notifier).choosePick,
    );
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(LammaSpace.gutter),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              PartyQuestionCard(
                item: item,
                total: q.total,
                direction: widget.direction,
                finale: q.finale,
                child: IgnorePointer(
                  ignoring: q.sending,
                  child: Focus(
                    skipTraversal: true,
                    canRequestFocus: false,
                    onFocusChange: (has) {
                      if (has != _typing) setState(() => _typing = has);
                    },
                    child: LiveAnswerInput(
                      key: ValueKey('input-${item.itemIdx}'),
                      item: item,
                      matchId: widget.matchId,
                      answered: false,
                      typing: q.typing,
                      hint: l10n.answerFieldHint,
                      onAnswer: (_) async {},
                      onDraft: (p) {
                        _draft.value = p;
                        // Time running out before Send still counts this answer.
                        ref.read(provider.notifier).setPending(p);
                      },
                      onSubmitDraft: _send,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: LammaSpace.md),
              if (q.finale)
                FinaleBadge(difficulty: q.level, bet: q.bet)
              else if (!_typing)
                WagerCard(grid: grid, hint: q.chosen == null ? l10n.pickValueHint : null),
            ],
          ),
        ),
        _SendBar(
          draft: _draft,
          grid: q.finale || !_typing ? null : grid,
          ready: q.finale || q.chosen != null,
          sending: q.sending,
          onSend: _send,
        ),
      ],
    );
  }
}

/// The one way an answer leaves: lit once there is an answer and a value.
class _SendBar extends StatelessWidget {
  const _SendBar({
    required this.draft,
    required this.grid,
    required this.ready,
    required this.sending,
    required this.onSend,
  });

  final ValueNotifier<AnswerPayload?> draft;

  /// The values, laid out as in their card, while the keyboard is up.
  final Widget? grid;
  final bool ready;
  final bool sending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.hairline)),
      ),
      child: Padding(
        // The match screen keeps its action bar in the scaffold's bottom slot, so the body
        // (and a SafeArea in it) never hears of Android's navigation bar: read the window's
        // own inset, which is 0 while the keyboard is up. A little more lifts the button
        // clear of a gesture bar.
        padding: EdgeInsets.fromLTRB(
          LammaSpace.gutter,
          LammaSpace.sm,
          LammaSpace.gutter,
          LammaSpace.sm + LammaSpace.xs + bottomSystemInset(context),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (grid != null) ...[grid!, const SizedBox(height: LammaSpace.sm)],
            ValueListenableBuilder<AnswerPayload?>(
              valueListenable: draft,
              builder: (context, value, _) => LammaButton(
                label: context.l10n.sendAnswer,
                icon: const Icon(LammaIcons.send),
                size: LammaButtonSize.md,
                loading: sending,
                onPressed: value != null && ready && !sending ? onSend : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
