import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/audio/haptics_service.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../progress/domain/progress.dart';

String _progressText(Mission m) => '${m.done ? m.target : m.progress.toInt()} / ${m.target}';

/// Today's missions as one card: every mission visible at once, each with its progress and
/// what it pays. Tapping one explains it and offers a way to play.
class MissionsCard extends StatelessWidget {
  const MissionsCard({required this.missions, required this.onPlay, super.key});

  final List<Mission> missions;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    if (missions.isEmpty) return const SizedBox.shrink();
    final done = missions.where((m) => m.done).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: l10n.missions,
          trailing: Text(
            l10n.countOf(done, missions.length),
            style: LammaType.statMd.copyWith(
              color: done == missions.length ? c.correct : c.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: LammaSpace.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
          child: GlowCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, mission) in missions.indexed) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: c.hairline,
                      indent: LammaSpace.lg,
                      endIndent: LammaSpace.lg,
                    ),
                  MissionRow(
                    key: ValueKey(mission.id),
                    mission: mission,
                    onTap: () => showMissionSheet(context, mission, onPlay: onPlay),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One mission: its progress and what it pays. When it completes under the player's eyes
/// (they come back from the play that finished it) the check pops with a small burst.
class MissionRow extends ConsumerStatefulWidget {
  const MissionRow({required this.mission, super.key, this.onTap});

  final Mission mission;
  final VoidCallback? onTap;

  @override
  ConsumerState<MissionRow> createState() => _MissionRowState();
}

class _MissionRowState extends ConsumerState<MissionRow> with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: Motion.bouncy,
    value: 1,
  );
  late final Animation<double> _popped = Tween<double>(
    begin: 0.4,
    end: 1,
  ).animate(CurvedAnimation(parent: _pop, curve: Motion.overshoot));
  final _check = GlobalKey();

  /// Completed while Home was under the play screen, or with the row out of sight: marked
  /// once the player is looking at it.
  bool _owed = false;

  /// The page's scroll, listened to while a mark is owed to a row the player is not looking at.
  ScrollPosition? _scroll;

  Mission get mission => widget.mission;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _celebrate();
  }

  @override
  void didUpdateWidget(MissionRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.mission.done && widget.mission.done) {
      _owed = true;
      // Held small until it is seen, so the check does not sit there full size first.
      if (context.motion.structure) _pop.value = 0;
      _celebrate();
    }
  }

  // A covered route and a tab that is not showing have their tickers off. Where the row is
  // on the page is known only after this frame's layout: the sections above may have moved.
  void _celebrate() {
    if (!_owed || !TickerMode.valuesOf(context).enabled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _celebrateIfSeen());
  }

  void _celebrateIfSeen() {
    if (!mounted || !_owed || !TickerMode.valuesOf(context).enabled) return;
    final box = _check.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached) return;
    final centre = box.localToGlobal(box.size.center(Offset.zero));
    final scroll = Scrollable.maybeOf(context)?.position;
    // On a page that does not scroll there is nothing to wait for.
    if (scroll != null && (scroll.isScrollingNotifier.value || !_onScreen(centre))) {
      _watch(scroll);
      return;
    }
    _unwatch();
    _owed = false;
    if (context.motion.structure) _pop.forward(from: 0);
    ref.read(hapticsProvider).correct();
    ConfettiBurst.show(context, origin: centre, count: 28, duration: Motion.celebrate);
  }

  /// Between the status bar and the tab bar: a burst from under the bar, or from a row
  /// scrolled away, would not say which mission it is for.
  bool _onScreen(Offset point) {
    final view = MediaQuery.of(context);
    return point.dy > view.padding.top && point.dy < view.size.height - view.padding.bottom;
  }

  /// Asks again each time the page comes to rest: a burst let go while the page moves is
  /// left behind by its row.
  void _watch(ScrollPosition scroll) {
    if (identical(_scroll, scroll)) return;
    _unwatch();
    _scroll = scroll..isScrollingNotifier.addListener(_celebrateIfSeen);
  }

  void _unwatch() {
    _scroll?.isScrollingNotifier.removeListener(_celebrateIfSeen);
    _scroll = null;
  }

  @override
  void dispose() {
    _unwatch();
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final done = mission.done;
    return InkWell(
      onTap: widget.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.md),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: done ? c.correctSoft : c.surfaceGlass,
                shape: LammaShape.squircle(LammaRadius.sm),
              ),
              child: LammaEmoji(mission.emoji, size: 28),
            ),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    mission.title,
                    style: LammaType.labelLg.copyWith(color: c.textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: LammaSpace.sm - 2),
                  Row(
                    children: [
                      Expanded(
                        child: LammaProgressBar(
                          value: mission.fraction,
                          height: 6,
                          color: done ? c.correct : c.saffron,
                        ),
                      ),
                      const SizedBox(width: LammaSpace.sm),
                      Text(
                        _progressText(mission),
                        textDirection: TextDirection.ltr,
                        style: LammaType.statSm.copyWith(color: c.textMuted),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: LammaSpace.md),
            if (done)
              ScaleTransition(
                scale: _popped,
                child: Icon(
                  LammaIcons.checkCircle,
                  key: _check,
                  size: LammaIconSize.lg,
                  color: c.correct,
                ),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  StatChip(StatKind.xp, '+${mission.rewardXp}', small: true),
                  const SizedBox(height: LammaSpace.xs),
                  StatChip(StatKind.coins, '+${mission.rewardCoins}', small: true),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> showMissionSheet(
  BuildContext context,
  Mission mission, {
  required VoidCallback onPlay,
}) {
  final c = context.colors;
  final l10n = context.l10n;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          LammaSpace.xl,
          LammaSpace.sm,
          LammaSpace.xl,
          LammaSpace.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                LammaEmoji(mission.emoji, size: 44),
                const SizedBox(width: LammaSpace.md),
                Expanded(
                  child: Text(
                    mission.title,
                    style: LammaType.displaySm.copyWith(color: c.textPrimary),
                  ),
                ),
                if (mission.done) Icon(LammaIcons.checkCircle, color: c.correct),
              ],
            ),
            const SizedBox(height: LammaSpace.lg),
            LammaProgressBar(value: mission.fraction, color: mission.done ? c.correct : c.saffron),
            const SizedBox(height: LammaSpace.sm),
            Row(
              children: [
                Text(
                  _progressText(mission),
                  style: LammaType.statMd.copyWith(color: c.textSecondary),
                  textDirection: TextDirection.ltr,
                ),
                const Spacer(),
                StatChip(StatKind.xp, '+${mission.rewardXp}'),
                const SizedBox(width: LammaSpace.md),
                StatChip(StatKind.coins, '+${mission.rewardCoins}'),
              ],
            ),
            if (!mission.done) ...[
              const SizedBox(height: LammaSpace.xl),
              LammaButton(
                label: l10n.playCta,
                icon: const Icon(LammaIcons.play),
                onPressed: () {
                  Navigator.of(sheet).pop();
                  onPlay();
                },
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
