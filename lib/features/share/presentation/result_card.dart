import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../gen/assets.gen.dart';
import '../../../shared/widgets/widgets.dart';
import '../../occasions/presentation/occasion_look.dart' show BuntingPainter;

/// What a result picture says. Names and scores only: no profile picture ever goes on one,
/// since it leaves the app.
sealed class ResultShare {
  const ResultShare({required this.title, required this.emoji, this.occasion});

  /// The game or the quiz that was played.
  final String title;
  final String emoji;

  /// Whose day the game was played for, in words; their picture never goes on this one.
  final ({String emoji, String line})? occasion;

  /// One player's own result: it asks who can do better, and not to join a room.
  bool get isDare => this is SoloShare || this is RiddlesShare || this is BoardShare;

  /// The best few are on the picture; a big room would not be readable.
  /// An occasion's card gives a line to whose day it was.
  int get rowsShown => occasion == null ? maxRows : maxRows - 1;
  static const maxRows = 5;
}

/// A game everyone played for themselves: the best first.
final class RanksShare extends ResultShare {
  const RanksShare({
    required super.title,
    required super.emoji,
    required this.rows,
    super.occasion,
  });

  final List<({int place, String name, int score})> rows;
}

/// A game of two sides; [winner] is null for a draw.
final class SidesShare extends ResultShare {
  const SidesShare({
    required super.title,
    required super.emoji,
    required this.sides,
    required this.winner,
    super.occasion,
  });

  final List<({String name, int score})> sides;
  final int? winner;
}

/// One player's round: [marks] is each question in order, right or not.
final class SoloShare extends ResultShare {
  const SoloShare({
    required super.title,
    required super.emoji,
    required this.score,
    required this.correct,
    required this.total,
    required this.marks,
  });

  final int score;
  final int correct;
  final int total;
  final List<bool> marks;
}

/// A month of nightly riddles so far: [nights] is each night in order, solved or not.
final class RiddlesShare extends ResultShare {
  const RiddlesShare({
    required super.title,
    required super.emoji,
    required this.points,
    required this.solved,
    required this.nights,
  });

  final int points;
  final int solved;
  final List<bool> nights;
}

/// One game with no quiz, played alone: its score, and [line] says how it was got.
final class BoardShare extends ResultShare {
  const BoardShare({
    required super.title,
    required super.emoji,
    required this.score,
    required this.line,
  });

  final int score;
  final String line;
}

/// The picture itself, 4:5 as a chat shows it whole. Drawn at [size] and saved at three
/// times that.
class ResultCard extends StatelessWidget {
  const ResultCard({required this.share, super.key});

  final ResultShare share;

  static const Size size = Size(320, 400);
  @override
  Widget build(BuildContext context) {
    final share = this.share;
    final occasion = share.occasion;
    final hue = occasion == null ? PaneHue.teal : PaneHue.rose;
    final pane = context.pane(hue);
    final l10n = context.l10n;
    return SizedBox.fromSize(
      size: size,
      // The picture is the same whatever text size the phone is set to.
      child: MediaQuery.withNoTextScaling(
        child: GlassPane(
          hue: hue,
          hero: true,
          shadow: false,
          radius: 0,
          glowAt: const Alignment(0, -0.3),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            children: [
              if (occasion != null) ...[
                const SizedBox(
                  height: 28,
                  width: double.infinity,
                  child: CustomPaint(painter: BuntingPainter()),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    LammaEmoji(occasion.emoji, size: 24),
                    const SizedBox(width: LammaSpace.sm),
                    Flexible(
                      child: Text(
                        occasion.line,
                        style: LammaType.displaySm.copyWith(color: pane.glow),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (share is RiddlesShare)
                    const Fanous(size: 34)
                  else
                    LammaEmoji(share.emoji, size: 28),
                  const SizedBox(width: LammaSpace.sm),
                  Flexible(
                    child: Text(
                      share.title,
                      style: LammaType.titleLg.copyWith(color: pane.on),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              Expanded(
                child: switch (share) {
                  RanksShare() => _Ranks(share, pane),
                  SidesShare() => _Sides(share, pane),
                  SoloShare() => _Solo(share, pane),
                  RiddlesShare() => _Nights(share, pane),
                  BoardShare() => _Board(share, pane),
                },
              ),
              Divider(height: 1, thickness: 1, color: pane.onFaint),
              const SizedBox(height: LammaSpace.md),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(LammaRadius.sm),
                    child: Assets.images.lammaMark.image(width: 36, height: 36),
                  ),
                  const SizedBox(width: LammaSpace.sm),
                  Expanded(
                    child: Text(
                      share.isDare ? l10n.shareCardDare : l10n.shareCardInvite,
                      style: LammaType.titleMd.copyWith(color: pane.on),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Ranks extends StatelessWidget {
  const _Ranks(this.share, this.pane);

  final RanksShare share;
  final PanePalette pane;

  @override
  Widget build(BuildContext context) {
    final winners = [
      for (final r in share.rows)
        if (r.place == 1) r.name,
    ];
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // The occasion's own line takes the crown's place.
        if (share.occasion == null) const LammaEmoji('👑', size: 48),
        Text(context.l10n.shareCardWinner, style: LammaType.labelLg.copyWith(color: pane.onMuted)),
        Text(
          winners.join('، '),
          style: LammaType.displayMd.copyWith(color: pane.glow),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: LammaSpace.sm),
        for (final r in share.rows.take(share.rowsShown))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Center(
                    child: switch (r.place) {
                      1 => const LammaEmoji('🥇', size: 22),
                      2 => const LammaEmoji('🥈', size: 22),
                      3 => const LammaEmoji('🥉', size: 22),
                      final n => Text('$n', style: LammaType.statMd.copyWith(color: pane.onMuted)),
                    },
                  ),
                ),
                const SizedBox(width: LammaSpace.sm),
                Expanded(
                  child: Text(
                    r.name,
                    style: LammaType.titleMd.copyWith(color: pane.on),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${r.score}',
                  style: LammaType.statMd.copyWith(color: pane.on),
                  textDirection: TextDirection.ltr,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Sides extends StatelessWidget {
  const _Sides(this.share, this.pane);

  final SidesShare share;
  final PanePalette pane;

  @override
  Widget build(BuildContext context) {
    final winner = share.winner;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // The occasion's own line takes its place.
        if (share.occasion == null) ...[
          LammaEmoji(winner == null ? '🤝' : '🏆', size: 72),
          const SizedBox(height: LammaSpace.sm),
        ],
        Text(
          winner == null ? context.l10n.teamDraw : context.l10n.shareCardWinner,
          style: LammaType.titleMd.copyWith(color: pane.onMuted),
        ),
        if (winner != null)
          Text(
            share.sides[winner].name,
            style: LammaType.displayMd.copyWith(color: pane.glow),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        const SizedBox(height: LammaSpace.lg),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, side) in share.sides.indexed) ...[
              if (i > 0) Text(':', style: LammaType.numberScore.copyWith(color: pane.onMuted)),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      '${side.score}',
                      style: LammaType.numberScore.copyWith(color: pane.on),
                      textDirection: TextDirection.ltr,
                    ),
                    Text(
                      side.name,
                      style: LammaType.labelLg.copyWith(color: pane.onMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _Solo extends StatelessWidget {
  const _Solo(this.share, this.pane);

  final SoloShare share;
  final PanePalette pane;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // The pane is dark in both themes, so the marks are the dark theme's.
    const c = LammaColors.dark;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        LammaEmoji(share.correct == share.total ? '🏆' : '⭐', size: 56),
        const SizedBox(height: LammaSpace.sm),
        Text(l10n.shareCardScore, style: LammaType.titleMd.copyWith(color: pane.onMuted)),
        Text(
          '${share.score}',
          style: LammaType.numberScore.copyWith(color: pane.on),
          textDirection: TextDirection.ltr,
        ),
        Text(
          l10n.shareCardRight(share.correct, share.total),
          style: LammaType.titleMd.copyWith(color: pane.glow),
        ),
        if (share.marks.isNotEmpty && share.marks.length <= 20) ...[
          const SizedBox(height: LammaSpace.md),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 5,
            runSpacing: 5,
            children: [
              for (final right in share.marks)
                Container(
                  width: 21,
                  height: 21,
                  decoration: BoxDecoration(
                    color: right ? c.correct : pane.onFaint,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Board extends StatelessWidget {
  const _Board(this.share, this.pane);

  final BoardShare share;
  final PanePalette pane;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      LammaEmoji(share.emoji, size: 84),
      const SizedBox(height: LammaSpace.md),
      Text(context.l10n.shareCardScore, style: LammaType.titleMd.copyWith(color: pane.onMuted)),
      Text(
        '${share.score}',
        style: LammaType.numberScore.copyWith(color: pane.on),
        textDirection: TextDirection.ltr,
      ),
      Text(
        share.line,
        style: LammaType.titleMd.copyWith(color: pane.glow),
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    ],
  );
}

class _Nights extends StatelessWidget {
  const _Nights(this.share, this.pane);

  final RiddlesShare share;
  final PanePalette pane;

  static const int _perRow = 6;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          '${share.points}',
          style: LammaType.numberScore.copyWith(color: pane.on),
          textDirection: TextDirection.ltr,
        ),
        Text(
          l10n.riddlesShareSolved(share.solved),
          style: LammaType.titleMd.copyWith(color: pane.glow),
        ),
        const SizedBox(height: LammaSpace.md),
        for (var i = 0; i < share.nights.length; i += _perRow)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final lit in share.nights.skip(i).take(_perRow))
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Fanous(size: 30, glow: lit ? 1 : 0.25),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
