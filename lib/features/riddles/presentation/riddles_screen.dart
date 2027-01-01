import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../home/presentation/widgets/daily_dose.dart' show Countdown;
import '../../rooms/data/rooms_repository.dart';
import '../../rooms/domain/room_models.dart';
import '../../share/presentation/result_card.dart';
import '../../share/presentation/share_result.dart';
import '../data/riddles_repository.dart';
import '../domain/riddles.dart';

/// «فوازير لمّة»: tonight's riddle, the month's thirty lanterns (lit as they are solved), and
/// the table with friends or with a pinned room.
class RiddlesScreen extends ConsumerWidget {
  const RiddlesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final data = ref.watch(riddleMonthProvider);
    final month = data.value;
    final season = month?.season;
    final Widget body;
    if (month != null && season != null) {
      body = RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(riddleTableProvider);
          ref.invalidate(riddleMonthProvider);
          await ref.read(riddleMonthProvider.future);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            LammaSpace.sm,
            LammaSpace.gutter,
            LammaSpace.xxl,
          ),
          children: [
            _Tonight(month: month, season: season),
            const SizedBox(height: LammaSpace.xl),
            SectionHeader(title: l10n.riddlesNights, padding: EdgeInsets.zero),
            const SizedBox(height: LammaSpace.xs),
            Text(
              l10n.riddlesHow(_clock(context, season.firstOpensAt.toLocal())),
              style: LammaType.bodyMd.copyWith(color: context.colors.textSecondary),
            ),
            const SizedBox(height: LammaSpace.md),
            _Lanterns(nights: month.nights),
            if (season.started) ...[const SizedBox(height: LammaSpace.xl), const _Table()],
          ],
        ),
      );
    } else if (data.isLoading && !data.hasError) {
      body = const Center(child: Mascot(size: 120, mood: MascotMood.thinking));
    } else {
      body = Center(
        child: data.hasError
            ? EmptyState(
                mood: MascotMood.sad,
                title: l10n.errorGeneric,
                actionLabel: l10n.retry,
                onAction: () => ref.invalidate(riddleMonthProvider),
              )
            : EmptyState(title: l10n.riddlesOver),
      );
    }
    return LammaScaffold(
      ambient: true,
      appBar: LammaAppBar(title: l10n.riddlesTitle),
      body: body,
    );
  }
}

/// «7:00 م», with the digits the rest of the app uses.
String _clock(BuildContext context, DateTime at) {
  final words = MaterialLocalizations.of(context);
  final half = at.hour < 12 ? words.anteMeridiemAbbreviation : words.postMeridiemAbbreviation;
  return '${DateFormat('h:mm', 'en').format(at)} $half';
}

/// The one lit pane: what there is to do tonight.
class _Tonight extends ConsumerWidget {
  const _Tonight({required this.month, required this.season});

  final RiddleMonth month;
  final RiddleSeason season;

  static const PaneHue _hue = PaneHue.amethyst;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final pane = context.pane(_hue);
    final tonight = month.tonight;
    final answer = tonight?.answer;
    final next = season.nextOpensAt;
    Widget line(String text) => Text(
      text,
      style: LammaType.bodyLg.copyWith(color: pane.onMuted),
      textAlign: TextAlign.center,
    );
    Widget title(String text) => Text(
      text,
      style: LammaType.displayMd.copyWith(color: pane.on),
      textAlign: TextAlign.center,
    );
    Widget clock(DateTime until) => Countdown(
      until: month.onThisPhone(until),
      style: LammaType.numberScore.copyWith(color: pane.glow),
    );

    final List<Widget> words;
    if (season.finished) {
      words = [title(l10n.riddlesOver)];
    } else if (tonight == null) {
      words = [line(l10n.riddlesFirstIn), clock(season.firstOpensAt)];
    } else if (answer == null) {
      words = [
        title(l10n.riddlesNightOf(tonight.night, season.nights)),
        const SizedBox(height: LammaSpace.xs),
        line(l10n.riddlesFullPoints(season.maxPoints)),
        const SizedBox(height: LammaSpace.lg),
        LammaButton(
          key: const ValueKey('riddles-tonight'),
          label: l10n.riddlesOpen,
          icon: const Icon(LammaIcons.play),
          kind: LammaButtonKind.accent,
          onPressed: () => context.push(Routes.riddle(tonight.night)),
        ),
      ];
    } else {
      words = [
        title(answer.points > 0 ? l10n.riddlesGot(answer.points) : l10n.riddlesGotNone),
        if (next != null) ...[
          const SizedBox(height: LammaSpace.sm),
          line(l10n.riddlesNextIn),
          clock(next),
        ],
        const SizedBox(height: LammaSpace.md),
        LammaButton(
          label: l10n.riddlesSeeAnswer,
          kind: LammaButtonKind.accent,
          onPressed: () => context.push(Routes.riddle(tonight.night)),
        ),
      ];
    }
    return GlassPane(
      hue: _hue,
      hero: true,
      radius: LammaRadius.xl,
      glowAt: const Alignment(0, -0.5),
      padding: const EdgeInsets.all(LammaSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: Fanous(size: 88)),
          const SizedBox(height: LammaSpace.sm),
          // The countdown is as wide as its digits; a big text size must not cut it.
          for (final w in words) w is Countdown ? FittedBox(fit: BoxFit.scaleDown, child: w) : w,
          if (season.started) ...[
            const SizedBox(height: LammaSpace.md),
            line(l10n.riddlesMine(month.me.points, month.me.solved, season.nights)),
            Center(
              child: TextButton.icon(
                key: const ValueKey('riddles-share'),
                onPressed: () =>
                    unawaited(showShareResult(context, share: riddlesShare(l10n, month))),
                style: TextButton.styleFrom(foregroundColor: pane.on),
                icon: const Icon(LammaIcons.share, size: LammaIconSize.sm),
                label: Text(l10n.shareResult),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The month as a picture to send: the lanterns lit so far and the points.
RiddlesShare riddlesShare(L10n l10n, RiddleMonth month) => RiddlesShare(
  title: l10n.riddlesTitle,
  emoji: '🏮',
  points: month.me.points,
  solved: month.me.solved,
  nights: [for (final n in month.nights) n.answer?.isCorrect ?? false],
);

/// Thirty lanterns, six to a row: lit when solved, dim when missed, locked until their night.
class _Lanterns extends StatelessWidget {
  const _Lanterns({required this.nights});

  final List<RiddleNight> nights;

  static const int _perRow = 6;

  @override
  Widget build(BuildContext context) => GridView.count(
    crossAxisCount: _perRow,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    mainAxisSpacing: LammaSpace.sm,
    crossAxisSpacing: LammaSpace.sm,
    childAspectRatio: 0.82,
    children: [for (final n in nights) _Lantern(n)],
  );
}

class _Lantern extends StatelessWidget {
  const _Lantern(this.night);

  final RiddleNight night;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final answer = night.answer;
    final solved = answer?.isCorrect ?? false;
    final tonight = night.state == NightState.open;
    final state = switch (answer) {
      _ when solved => l10n.riddlesStateSolved,
      != null => l10n.riddlesStateWrong,
      _ when tonight => l10n.riddlesOpen,
      _ when night.isOpen => l10n.riddlesStateMissed,
      _ => l10n.riddlesLocked,
    };
    return Semantics(
      button: true,
      label: '${l10n.riddlesNight(night.night)}، $state',
      excludeSemantics: true,
      child: Squishy(
        key: ValueKey('lantern-${night.night}'),
        onTap: () {
          if (night.isOpen) {
            unawaited(context.push(Routes.riddle(night.night)));
          } else {
            showToast(context, l10n.riddlesLocked);
          }
        },
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: solved ? c.saffron.withValues(alpha: 0.14) : c.surface,
            shape: LammaShape.squircle(
              LammaRadius.md,
              side: BorderSide(
                color: solved || tonight ? c.saffron : c.outline,
                width: tonight ? 2 : 1,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(LammaSpace.xs),
            child: FittedBox(
              child: Column(
                children: [
                  SizedBox(
                    height: 30,
                    child: Center(
                      child: night.isOpen
                          ? Fanous(
                              size: 30,
                              // Lit, waiting for an answer, or gone out.
                              glow: solved || tonight && answer == null
                                  ? 1
                                  : answer == null
                                  ? 0.6
                                  : 0.3,
                            )
                          : Icon(LammaIcons.lock, size: LammaIconSize.sm, color: c.textMuted),
                    ),
                  ),
                  Text(
                    '${night.night}',
                    style: LammaType.statMd.copyWith(
                      color: solved || tonight ? c.saffronText : c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Who solved the most: my friends and me, or everyone who keeps one of my pinned rooms.
class _Table extends ConsumerStatefulWidget {
  const _Table();

  @override
  ConsumerState<_Table> createState() => _TableState();
}

class _TableState extends ConsumerState<_Table> {
  String? _roomId;

  Future<void> _addFriends() async {
    if (!await ensureAccount(context, ref, AccountAction.sendFriendRequest) || !mounted) return;
    unawaited(context.push(Routes.friends));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final me = ref.watch(authControllerProvider.select((s) => s.user?.id));
    final pinned = ref.watch(flagProvider(FlagKeys.rooms))
        ? [
            for (final r in ref.watch(myRoomsProvider).value ?? const <RoomSummary>[])
              if (r.isPinned) r,
          ]
        : const <RoomSummary>[];
    final table = ref.watch(riddleTableProvider(roomId: _roomId));
    final rows = table.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: l10n.riddlesTable, padding: EdgeInsets.zero),
        if (pinned.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.sm),
          Wrap(
            spacing: LammaSpace.sm,
            runSpacing: LammaSpace.sm,
            children: [
              ChoiceChip(
                label: Text(l10n.riddlesFriends),
                selected: _roomId == null,
                onSelected: (_) => setState(() => _roomId = null),
              ),
              for (final r in pinned)
                ChoiceChip(
                  key: ValueKey('table-${r.id}'),
                  label: Text(r.title?.trim() ?? l10n.tabLive),
                  selected: _roomId == r.id,
                  onSelected: (_) => setState(() => _roomId = r.id),
                ),
            ],
          ),
        ],
        const SizedBox(height: LammaSpace.md),
        if (rows == null)
          table.hasError
              ? Center(
                  child: LammaButton(
                    label: l10n.retry,
                    kind: LammaButtonKind.secondary,
                    size: LammaButtonSize.md,
                    expand: false,
                    onPressed: () => ref.invalidate(riddleTableProvider(roomId: _roomId)),
                  ),
                )
              : const Center(child: Mascot(size: 64, mood: MascotMood.thinking))
        else ...[
          GlowCard(
            padding: const EdgeInsets.symmetric(vertical: LammaSpace.sm),
            child: Column(
              children: [for (final r in rows) _TableRow(row: r, mine: r.user.id == me)],
            ),
          ),
          if (_roomId == null && rows.length <= 1) ...[
            const SizedBox(height: LammaSpace.md),
            Text(
              l10n.riddlesAlone,
              style: LammaType.bodyMd.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.sm),
            Center(
              child: LammaButton(
                label: l10n.riddlesAddFriends,
                icon: const Icon(LammaIcons.userAdd),
                kind: LammaButtonKind.secondary,
                size: LammaButtonSize.md,
                expand: false,
                onPressed: _addFriends,
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({required this.row, required this.mine});

  final RiddleRow row;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ColoredBox(
      color: mine ? c.saffron.withValues(alpha: 0.1) : Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
        child: Row(
          children: [
            SizedBox(
              width: 32,
              child: Center(
                child: switch (row.rank) {
                  // A medal is for points, not for being first in a table of zeros.
                  1 when row.points > 0 => const LammaEmoji('🥇', size: 24),
                  2 when row.points > 0 => const LammaEmoji('🥈', size: 24),
                  3 when row.points > 0 => const LammaEmoji('🥉', size: 24),
                  final n => Text('$n', style: LammaType.statMd.copyWith(color: c.textSecondary)),
                },
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            UserAvatar(name: row.user.name, imageUrl: row.user.avatarUrl, size: 36),
            const SizedBox(width: LammaSpace.sm),
            Expanded(
              child: Text(
                row.user.name,
                style: LammaType.titleMd.copyWith(color: c.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Fanous(size: 18),
            const SizedBox(width: 2),
            Text('${row.solved}', style: LammaType.statMd.copyWith(color: c.textSecondary)),
            const SizedBox(width: LammaSpace.md),
            Text('${row.points}', style: LammaType.statMd.copyWith(color: c.textPrimary)),
          ],
        ),
      ),
    );
  }
}
