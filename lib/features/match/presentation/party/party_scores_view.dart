import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/motion/motion.dart';
import '../../data/match_controller.dart';
import '../../domain/match_models.dart';
import 'party_format.dart';
import 'party_parts.dart';

/// A player's running total.
class ScorePill extends StatelessWidget {
  const ScorePill({required this.score, super.key, this.animate = false, this.from});

  final int score;
  final bool animate;

  /// Where the count starts: the total before the last question.
  final int? from;

  /// A score below zero with a true minus sign: the hyphen sits too low
  /// beside tabular digits.
  static String signed(int n) => n < 0 ? '−${-n}' : '$n';

  /// [signed] for the middle of a sentence: isolated, so that Arabic keeps
  /// the sign in front of its digits.
  static String inText(int n) => n < 0 ? '\u2066${signed(n)}\u2069' : '$n';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = LammaType.statMd.copyWith(color: c.onSaffron);
    return Container(
      constraints: const BoxConstraints(minWidth: 40),
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm + 2, vertical: 6),
      decoration: ShapeDecoration(color: c.saffron, shape: const StadiumBorder()),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: animate
            ? CountUp(
                value: score,
                from: from ?? score,
                style: style,
                duration: Motion.slow,
                format: signed,
              )
            : Text(signed(score), style: style, textAlign: TextAlign.center),
      ),
    );
  }
}

/// What a question moved for a player: green up, rose down.
class ScoreDelta extends StatelessWidget {
  const ScoreDelta({required this.points, super.key});

  final int points;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tone = points > 0 ? c.correct : (points < 0 ? c.wrong : c.textMuted);
    final text = points > 0 ? '+$points' : ScorePill.signed(points);
    return Text(
      text,
      style: LammaType.statMd.copyWith(color: tone),
      textDirection: TextDirection.ltr,
    );
  }
}

/// Everyone in rank order: place, face, name, what the last question moved
/// and the total. Players level on points share a place.
class PartyScoresCard extends ConsumerWidget {
  const PartyScoresCard({required this.matchId, super.key, this.deltas = true});

  final String matchId;

  /// Show what the item on screen moved for each player.
  final bool deltas;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final v = ref.watch(
      matchControllerProvider(matchId)
          .select((s) => (standings: s.standings, reveal: s.reveal, me: s.me, host: s.hostUserId)),
    );
    final order = ranked(v.standings);
    return PartyCard(
      title: context.l10n.scoresTitle,
      trailing: CountChip('${order.length}'),
      children: [
        for (final (i, s) in order.indexed)
          StaggerIn(
            index: i,
            child: RepaintBoundary(
              child: _ScoreRow(
                key: ValueKey('score-${s.userId}'),
                standing: s,
                place: placeOf(order, s),
                delta: deltas ? v.reveal?.forUser(s.userId)?.points : null,
                mine: s.userId == v.me,
                host: s.userId == v.host,
                nameColor: c.textPrimary,
              ),
            ),
          ),
      ],
    );
  }
}

class _ScoreRow extends StatelessWidget {
  const _ScoreRow({
    required this.standing,
    required this.place,
    required this.delta,
    required this.mine,
    required this.host,
    required this.nameColor,
    super.key,
  });

  final Standing standing;
  final int place;
  final int? delta;
  final bool mine;
  final bool host;
  final Color nameColor;

  @override
  Widget build(BuildContext context) {
    return PartyRow(
      mine: mine,
      children: [
        PlaceMedal(place: place),
        const SizedBox(width: LammaSpace.sm),
        PlayerFace(
          userId: standing.userId,
          name: standing.name,
          avatarUrl: standing.avatarUrl,
          host: host,
        ),
        const SizedBox(width: LammaSpace.md),
        Expanded(
          child: Text(
            standing.name,
            style: LammaType.titleMd.copyWith(color: nameColor),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (delta != null) ...[const SizedBox(width: LammaSpace.sm), ScoreDelta(points: delta!)],
        const SizedBox(width: LammaSpace.md),
        ScorePill(score: standing.score, animate: true, from: standing.score - (delta ?? 0)),
      ],
    );
  }
}

/// LEADERBOARD: the scores after a question, held until the host moves on.
class PartyScoresView extends StatelessWidget {
  const PartyScoresView({required this.matchId, super.key});

  final String matchId;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(LammaSpace.gutter),
    children: [PartyScoresCard(matchId: matchId)],
  );
}
