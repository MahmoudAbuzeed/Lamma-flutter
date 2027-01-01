import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/audio/haptics_service.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../play/domain/answer_payload.dart';
import '../../../rooms/presentation/team_look.dart';
import '../../data/match_controller.dart';
import '../../domain/match_models.dart';
import '../../domain/team_play.dart';
import '../live_answer_input.dart';
import '../match_widgets.dart';
import '../party/party_parts.dart' show PartyQuestionCard;
import 'team_format.dart';

/// QUESTION and LOCKED: the question, what my side suggests, and under them
/// the captain's lock or the word that it is done.
class TeamQuestionView extends ConsumerStatefulWidget {
  const TeamQuestionView({required this.matchId, required this.direction, super.key});

  final String matchId;
  final TextDirection direction;

  @override
  ConsumerState<TeamQuestionView> createState() => _TeamQuestionViewState();
}

class _TeamQuestionViewState extends ConsumerState<TeamQuestionView> {
  final _draft = ValueNotifier<AnswerPayload?>(null);

  /// What the input opens with; [_opened] goes up to open it again on a
  /// teammate's answer the captain took up.
  AnswerPayload? _initial;
  int _opened = 0;

  /// The answer field has the keyboard. The scaffold hides the keyboard's
  /// inset from its body, so focus is what the bar under the question goes by.
  bool _typing = false;

  MatchController get _match => ref.read(matchControllerProvider(widget.matchId).notifier);

  @override
  void initState() {
    super.initState();
    // Back after a dropped connection: what I had suggested is still mine.
    _initial = ref.read(matchControllerProvider(widget.matchId)).mySuggestion;
    _draft.value = _initial;
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  /// A tap is a suggestion at once; text waits for the button, or for the end
  /// of the time ([MatchController.setPending]).
  void _onDraft(AnswerPayload? payload, {required bool text}) {
    _draft.value = payload;
    _match.setPending(payload);
    if (payload != null && !text) unawaited(_suggest());
  }

  Future<void> _suggest() async {
    final payload = _draft.value;
    if (payload == null) return;
    final status = await _match.suggest(payload);
    if (!mounted || status == null) return;
    if (status == 'accepted') {
      ref.read(hapticsProvider).tap();
    } else if (status == 'wrong_phase') {
      showToastShort(context, context.l10n.timeUp);
    }
  }

  /// The captain takes up what somebody suggested: it becomes their own pick.
  void _adopt(Map<String, dynamic> raw) {
    final payload = AnswerPayload.fromJson(raw);
    if (payload == null) return;
    setState(() {
      _initial = payload;
      _opened++;
    });
    _onDraft(payload, text: false);
  }

  Future<void> _lock() async {
    final payload = _draft.value;
    if (payload == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final status = await _match.lockTeam(payload);
    if (!mounted || status == null) return;
    switch (status) {
      case 'accepted':
        ref.read(hapticsProvider).correct();
      case 'late' || 'wrong_phase':
        ref.read(hapticsProvider).wrong();
        showToastShort(context, context.l10n.timeUp);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = matchControllerProvider(widget.matchId);
    final q = ref.watch(
      provider.select(
        (s) => (
          item: s.item,
          total: s.itemCount,
          typing: s.typedAnswers,
          open: s.canSuggest,
          lost: s.lostToLeaving && !s.myTeamLocked,
          captain: s.isCaptain,
          team: s.myTeam,
          mates: s.teamPlay?.row(s.myTeam)?.members.length ?? 0,
        ),
      ),
    );
    final item = q.item;
    if (item == null) return const Center(child: CircularProgressIndicator());
    final text = takesText(item, typing: q.typing);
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
                child: Opacity(
                  opacity: q.open ? 1 : 0.6,
                  child: IgnorePointer(
                    ignoring: !q.open,
                    child: Focus(
                      skipTraversal: true,
                      canRequestFocus: false,
                      onFocusChange: (has) {
                        if (has != _typing) setState(() => _typing = has);
                      },
                      child: LiveAnswerInput(
                        key: ValueKey('team-input-${item.itemIdx}-$_opened'),
                        item: item,
                        matchId: widget.matchId,
                        answered: !q.open,
                        typing: q.typing,
                        initial: _initial,
                        hint: context.l10n.answerFieldHint,
                        onAnswer: (_) async {},
                        onDraft: (p) => _onDraft(p, text: text),
                        onSubmitDraft: _suggest,
                      ),
                    ),
                  ),
                ),
              ),
              if (q.team != null) ...[
                const SizedBox(height: LammaSpace.md),
                _SideAnswer(matchId: widget.matchId),
                // Alone on a side there is nobody to agree with.
                if (q.mates > 1)
                  _Suggestions(
                    matchId: widget.matchId,
                    onAdopt: q.captain && q.open ? _adopt : null,
                  ),
              ],
            ],
          ),
        ),
        _TeamBar(
          matchId: widget.matchId,
          draft: _draft,
          text: text,
          tight: _typing,
          lost: q.lost,
          onSuggest: _suggest,
          onLock: _lock,
        ),
      ],
    );
  }
}

/// My side's locked answer, once there is one.
class _SideAnswer extends ConsumerWidget {
  const _SideAnswer({required this.matchId});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final (answer, team, item) = ref.watch(
      matchControllerProvider(matchId).select((s) => (s.teamPlay?.answer, s.myTeam, s.item)),
    );
    if (answer == null || team == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.md),
      child: PopIn(
        child: GlowCard(
          borderSide: BorderSide(color: teamColor(context, team), width: 2),
          child: Row(
            children: [
              const LammaEmoji('🔒', size: LammaIconSize.xl),
              const SizedBox(width: LammaSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.teamLockedAnswer,
                      style: LammaType.labelMd.copyWith(color: c.textSecondary),
                    ),
                    AnswerFace(
                      item: item,
                      payload: answer.payload,
                      style: LammaType.titleLg.copyWith(color: c.textPrimary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What each member of my side would answer, equal answers together, the most
/// suggested first. The captain can take one up with a tap ([onAdopt]).
class _Suggestions extends ConsumerWidget {
  const _Suggestions({required this.matchId, required this.onAdopt});

  final String matchId;
  final ValueChanged<Map<String, dynamic>>? onAdopt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final v = ref.watch(
      matchControllerProvider(matchId).select(
        (s) => (
          suggestions: s.teamPlay?.suggestions ?? const <String, Map<String, dynamic>>{},
          item: s.item,
          me: s.me,
          captain: s.teamPlay?.row(s.myTeam)?.captainId,
          team: s.myTeam ?? 0,
        ),
      ),
    );
    final groups = groupSuggestions(v.suggestions);
    final mine = v.suggestions[v.me];
    final match = ref.read(matchControllerProvider(matchId));
    return RepaintBoundary(
      child: GlowCard(
        padding: const EdgeInsets.symmetric(vertical: LammaSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg),
              child: Text(
                l10n.teamSuggestions,
                style: LammaType.titleMd.copyWith(color: c.textPrimary),
              ),
            ),
            const SizedBox(height: LammaSpace.xs),
            if (groups.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: LammaSpace.lg,
                  vertical: LammaSpace.sm,
                ),
                child: Text(
                  l10n.teamNoSuggestions,
                  style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                ),
              )
            else
              for (final g in groups)
                _SuggestionRow(
                  group: g,
                  item: v.item,
                  color: teamColor(context, v.team),
                  chosen: sameAnswer(g.payload, mine),
                  onTap: onAdopt == null || sameAnswer(g.payload, mine)
                      ? null
                      : () => onAdopt!(g.payload),
                  faces: [
                    for (final id in g.userIds)
                      TeamFace(
                        player: match.standingOf(id),
                        captain: id == v.captain,
                        mine: id == v.me,
                      ),
                  ],
                ),
          ],
        ),
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({
    required this.group,
    required this.item,
    required this.color,
    required this.chosen,
    required this.onTap,
    required this.faces,
  });

  final SuggestionGroup group;
  final MatchItem? item;
  final Color color;

  /// My own suggestion is in this group.
  final bool chosen;
  final VoidCallback? onTap;
  final List<Widget> faces;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final row = Container(
      margin: const EdgeInsets.symmetric(horizontal: LammaSpace.sm, vertical: LammaSpace.xs / 2),
      padding: const EdgeInsets.all(LammaSpace.sm),
      constraints: const BoxConstraints(minHeight: 56),
      decoration: ShapeDecoration(
        color: chosen ? color.withValues(alpha: 0.12) : c.surfaceGlass,
        shape: LammaShape.squircle(
          LammaRadius.md + context.feel.radiusBoost,
          side: BorderSide(color: chosen ? color : c.hairline, width: chosen ? 2 : 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: AnswerFace(item: item, payload: group.payload),
          ),
          const SizedBox(width: LammaSpace.sm),
          Flexible(
            child: Wrap(
              spacing: LammaSpace.xs,
              runSpacing: LammaSpace.xs,
              alignment: WrapAlignment.end,
              children: faces,
            ),
          ),
          const SizedBox(width: LammaSpace.sm),
          Text(
            '${group.userIds.length}',
            style: LammaType.statMd.copyWith(color: c.textSecondary),
            textDirection: TextDirection.ltr,
          ),
        ],
      ),
    );
    if (onTap == null) return row;
    return Squishy(onTap: onTap, child: row);
  }
}

/// A member's picture; the captain wears the star.
class TeamFace extends StatelessWidget {
  const TeamFace({
    required this.player,
    super.key,
    this.captain = false,
    this.mine = false,
    this.size = 32,
  });

  final Standing? player;
  final bool captain;
  final bool mine;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final name = player?.name ?? '';
    final label = mine ? l10n.teamYou : name;
    return Semantics(
      label: captain ? '$label, ${l10n.captain}' : label,
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          UserAvatar(userId: player?.userId, name: name, imageUrl: player?.avatarUrl, size: size),
          if (captain)
            PositionedDirectional(
              top: -size * 0.16,
              end: -size * 0.16,
              child: DecoratedBox(
                decoration: ShapeDecoration(color: c.surface, shape: const CircleBorder()),
                child: Icon(LammaIcons.starFilled, size: size * 0.5, color: c.coin),
              ),
            ),
        ],
      ),
    );
  }
}

/// Pinned under the question: what this player can do about it now.
class _TeamBar extends ConsumerWidget {
  const _TeamBar({
    required this.matchId,
    required this.draft,
    required this.text,
    required this.tight,
    required this.lost,
    required this.onSuggest,
    required this.onLock,
  });

  final String matchId;
  final ValueNotifier<AnswerPayload?> draft;
  final bool text;

  /// The keyboard is up: the button alone, without the line over it.
  final bool tight;
  final bool lost;
  final VoidCallback onSuggest;
  final VoidCallback onLock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final v = ref.watch(
      matchControllerProvider(matchId).select((s) {
        final row = s.teamPlay?.row(s.myTeam);
        return (
          team: s.myTeam,
          open: s.canSuggest,
          captain: s.isCaptain,
          captainName: row?.captainId == null ? '' : (s.standingOf(row!.captainId!)?.name ?? ''),
          locked: s.myTeamLocked,
          both: s.teamPlay?.locked.length == teamSides.length || s.phaseKind == MatchPhase.locked,
          locking: s.teamPlay?.locking ?? false,
          mine: s.teamPlay?.suggestions[s.me],
        );
      }),
    );
    Widget line(String words) => Text(
      words,
      textAlign: TextAlign.center,
      style: LammaType.labelLg.copyWith(color: c.textSecondary),
    );
    final List<Widget> children;
    if (v.team == null) {
      children = [line(l10n.spectatingLabel)];
    } else if (v.locked) {
      children = [line(v.both ? l10n.teamLockedAnswer : l10n.teamWaitOther)];
    } else if (lost) {
      children = [LeftAppLine(text: l10n.leftAppLiveLost)];
    } else if (!v.open) {
      children = [line(l10n.timeUp)];
    } else {
      final button = ValueListenableBuilder<AnswerPayload?>(
        valueListenable: draft,
        builder: (context, value, _) => v.captain
            ? LammaButton(
                label: l10n.teamLock,
                icon: const Icon(LammaIcons.lock),
                size: LammaButtonSize.md,
                loading: v.locking,
                onPressed: value == null || v.locking ? null : onLock,
              )
            : LammaButton(
                label: l10n.teamSuggest,
                icon: const Icon(LammaIcons.send),
                size: LammaButtonSize.md,
                onPressed: value == null || sameAnswer(value.toJson(), v.mine) ? null : onSuggest,
              ),
      );
      children = [
        if (!tight) line(v.captain ? l10n.teamCaptainHint : l10n.teamMemberHint(v.captainName)),
        // A tap is already a suggestion: a member needs a button only for text.
        if (v.captain || text) ...[if (!tight) const SizedBox(height: LammaSpace.sm), button],
      ];
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter, vertical: LammaSpace.sm),
        child: SizedBox(
          width: double.infinity,
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    );
  }
}
