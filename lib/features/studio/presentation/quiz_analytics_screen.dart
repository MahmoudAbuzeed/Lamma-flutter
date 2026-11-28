import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../monetization/data/subscription_repository.dart';
import '../data/studio_repository.dart';

/// `GET /studio/quizzes/:id/analytics`: lifetime totals, the last N days,
/// a plays-per-day bar strip and, with the Pro capability, per-question rates.
class QuizAnalyticsScreen extends ConsumerStatefulWidget {
  const QuizAnalyticsScreen({required this.quizId, super.key, this.title});

  final String quizId;
  final String? title;

  @override
  ConsumerState<QuizAnalyticsScreen> createState() => _QuizAnalyticsScreenState();
}

class _QuizAnalyticsScreenState extends ConsumerState<QuizAnalyticsScreen> {
  int _days = 30;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final data = ref.watch(quizAnalyticsProvider(widget.quizId, days: _days));
    final launchPerk =
        ref.watch(entitlementsProvider).value?.isLaunchPerk(Capability.creatorAnalytics) ?? false;
    return LammaScaffold(
      accent: c.lilac,
      appBar: LammaAppBar(title: widget.title ?? l10n.analytics),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(describeError(context, e))),
        data: (a) {
          final lifetime = (a['lifetime'] as Map<String, dynamic>?) ?? const {};
          final window = (a['window'] as Map<String, dynamic>?) ?? const {};
          final series = (a['series'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
          final items = (a['items'] as List<dynamic>?)?.cast<Map<String, dynamic>>();
          num n(Map<String, dynamic> m, String k) => (m[k] as num?) ?? 0;
          return ListView(
            padding: const EdgeInsets.fromLTRB(
              LammaSpace.gutter,
              0,
              LammaSpace.gutter,
              LammaSpace.xxl,
            ),
            children: [
              Row(
                children: [
                  _Metric(emoji: '🎮', label: l10n.totalPlays, value: '${n(lifetime, 'plays')}'),
                  const SizedBox(width: LammaSpace.sm),
                  _Metric(emoji: '🏁', label: l10n.finishes, value: '${n(lifetime, 'finishes')}'),
                  const SizedBox(width: LammaSpace.sm),
                  _Metric(
                    emoji: '⭐',
                    label: '${n(lifetime, 'ratingCount')}',
                    value: lifetime['rating'] == null ? '–' : '${lifetime['rating']}',
                  ),
                  const SizedBox(width: LammaSpace.sm),
                  _Metric(emoji: '❤', label: l10n.favorites, value: '${n(lifetime, 'favorites')}'),
                ],
              ),
              const SizedBox(height: LammaSpace.lg),
              SegmentedButton<int>(
                segments: [
                  for (final d in const [7, 30, 90])
                    ButtonSegment(value: d, label: Text(l10n.analyticsDays(d))),
                ],
                selected: {_days},
                onSelectionChanged: (s) => setState(() => _days = s.first),
              ),
              const SizedBox(height: LammaSpace.md),
              GlowCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _Inline(label: l10n.totalPlays, value: '${n(window, 'plays')}'),
                        _Inline(label: l10n.avgScore, value: '${n(window, 'avgScore')}'),
                        if (a['completion'] != null)
                          _Inline(label: l10n.completion, value: '${a['completion']}%'),
                        if (a['gaveUpRate'] != null)
                          _Inline(label: l10n.gaveUpRate, value: '${a['gaveUpRate']}%'),
                      ],
                    ),
                    const SizedBox(height: LammaSpace.lg),
                    RepaintBoundary(
                      child: SizedBox(height: 96, child: _SeriesBars(series: series)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: LammaSpace.lg),
              if (items == null)
                GlowCard(
                  child: Row(
                    children: [
                      const LammaEmoji('🔒', size: LammaIconSize.xl),
                      const SizedBox(width: LammaSpace.md),
                      Expanded(
                        child: Text(
                          l10n.analyticsLocked,
                          style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                if (launchPerk)
                  Padding(
                    padding: const EdgeInsets.only(bottom: LammaSpace.md),
                    child: Row(
                      children: [
                        const LammaEmoji('🎁', size: LammaIconSize.md),
                        const SizedBox(width: LammaSpace.sm),
                        Expanded(
                          child: Text(
                            l10n.launchPerkStats,
                            style: LammaType.bodySm.copyWith(color: c.textSecondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                for (final (i, it) in items.indexed)
                  StaggerIn(
                    index: i,
                    child: _ItemRow(item: it, index: i),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.emoji, required this.label, required this.value});

  final String emoji;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: GlowCard(
        padding: const EdgeInsets.symmetric(vertical: LammaSpace.md, horizontal: LammaSpace.xs),
        child: Column(
          children: [
            LammaEmoji(emoji, size: LammaIconSize.lg),
            const SizedBox(height: LammaSpace.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: LammaType.statLg.copyWith(color: c.textPrimary),
                textDirection: TextDirection.ltr,
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: LammaType.labelSm.copyWith(color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _Inline extends StatelessWidget {
  const _Inline({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: LammaType.statLg.copyWith(color: c.saffronText),
            textDirection: TextDirection.ltr,
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: LammaType.labelSm.copyWith(color: c.textMuted),
          ),
        ],
      ),
    );
  }
}

/// One bar per day, plays in lilac with finishes overlaid in mint.
class _SeriesBars extends StatelessWidget {
  const _SeriesBars({required this.series});

  final List<Map<String, dynamic>> series;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (series.isEmpty) {
      return Center(
        child: Text(context.l10n.noData, style: LammaType.labelMd.copyWith(color: c.textMuted)),
      );
    }
    return CustomPaint(
      painter: _BarsPainter(
        plays: [for (final s in series) ((s['plays'] as num?) ?? 0).toDouble()],
        finishes: [for (final s in series) ((s['finishes'] as num?) ?? 0).toDouble()],
        playColor: c.lilac.withValues(alpha: 0.55),
        finishColor: c.correct,
        baseline: c.hairline,
        rtl: Directionality.of(context) == TextDirection.rtl,
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.plays,
    required this.finishes,
    required this.playColor,
    required this.finishColor,
    required this.baseline,
    required this.rtl,
  });

  final List<double> plays;
  final List<double> finishes;
  final Color playColor;
  final Color finishColor;
  final Color baseline;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final maxV = plays.fold<double>(1, math.max);
    final slot = size.width / plays.length;
    final barW = math.max(2, slot * 0.6).toDouble();
    final playPaint = Paint()..color = playColor;
    final finishPaint = Paint()..color = finishColor;
    for (var i = 0; i < plays.length; i++) {
      // Time runs with the reading direction.
      final x = (rtl ? plays.length - 1 - i : i) * slot + (slot - barW) / 2;
      final h = size.height * plays[i] / maxV;
      final fh = size.height * finishes[i] / maxV;
      final r = Radius.circular(barW / 2);
      canvas
        ..drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(x, size.height - h, barW, h),
            topLeft: r,
            topRight: r,
          ),
          playPaint,
        )
        ..drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(x, size.height - fh, barW, fh),
            topLeft: r,
            topRight: r,
          ),
          finishPaint,
        );
    }
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()
        ..color = baseline
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.plays != plays || old.finishes != finishes || old.rtl != rtl;
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.index});

  final Map<String, dynamic> item;
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final rate = (item['correctRate'] as num?)?.toInt();
    final wrong = item['popularWrong'] as List<dynamic>? ?? const [];
    final color = rate == null
        ? c.textMuted
        : rate >= 70
        ? c.correct
        : rate >= 40
        ? c.saffron
        : c.wrong;
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.sm),
      child: GlowCard(
        padding: const EdgeInsets.all(LammaSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '${index + 1}',
                  style: LammaType.statMd.copyWith(color: c.textMuted),
                  textDirection: TextDirection.ltr,
                ),
                const SizedBox(width: LammaSpace.sm),
                Expanded(
                  child: EmojiText(
                    item['prompt']?.toString() ?? item['itemId']?.toString() ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: LammaType.bodyMd.copyWith(color: c.textPrimary),
                  ),
                ),
                const SizedBox(width: LammaSpace.sm),
                Text(
                  rate == null ? '–' : '$rate%',
                  style: LammaType.statLg.copyWith(color: color),
                  textDirection: TextDirection.ltr,
                ),
              ],
            ),
            const SizedBox(height: LammaSpace.sm),
            LammaProgressBar(value: (rate ?? 0) / 100, height: 6, color: color),
            if (wrong.isNotEmpty) ...[
              const SizedBox(height: LammaSpace.sm),
              Text(
                '${l10n.popularWrong}: ${wrong.map(_wrongText).join('، ')}',
                style: LammaType.labelSm.copyWith(color: c.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _wrongText(dynamic w) =>
      w is Map ? '${w['answer'] ?? w['value'] ?? w['text'] ?? ''} ×${w['count'] ?? ''}' : '$w';
}
