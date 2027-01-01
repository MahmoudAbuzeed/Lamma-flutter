import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/socket/ack.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../games/presentation/game_look.dart';
import '../../games/presentation/game_steps.dart';
import '../../share/presentation/result_card.dart';
import '../../share/presentation/share_result.dart';
import '../data/room_controller.dart';
import '../domain/evening.dart';

/// The art of «سهرة», wherever it is named.
const String eveningEmoji = '🎲';

/// At the top of the lobby of a room made for a night of games.
class EveningLobbyHeader extends StatelessWidget {
  const EveningLobbyHeader({super.key, this.onChange});

  /// Host: plays something else.
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.lg),
      child: Row(
        children: [
          const LammaEmoji(eveningEmoji, size: 44),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.eveningTitle, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
                Text(l10n.eveningLine, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
              ],
            ),
          ),
          if (onChange != null) ...[
            const SizedBox(width: LammaSpace.sm),
            TextButton(onPressed: onChange, child: Text(l10n.changeQuiz)),
          ],
        ],
      ),
    );
  }
}

/// How a night goes, before it starts.
class EveningSteps extends StatelessWidget {
  const EveningSteps({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return StepsCard(
      title: l10n.howToPlay,
      steps: [
        (emoji: eveningEmoji, text: l10n.eveningStep1),
        (emoji: '🥇', text: l10n.eveningStep2),
        (emoji: '🏆', text: l10n.eveningStep3),
      ],
      lasts: l10n.eveningLasts,
    );
  }
}

/// The running table of a night: where it stands in its games, who has what, and what comes
/// next. In the lobby and under each game's podium.
class EveningCard extends ConsumerWidget {
  const EveningCard({required this.roomId, super.key});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final evening = ref.watch(roomControllerProvider(roomId).select((r) => r.evening));
    if (evening == null) return const SizedBox.shrink();
    final c = context.colors;
    final l10n = context.l10n;
    final myId = ref.watch(authControllerProvider.select((s) => s.user?.id ?? ''));
    final isHost = ref.watch(roomControllerProvider(roomId).select((r) => r.iAmHost));
    final gained = {
      for (final p in evening.last?.places ?? const <EveningPlace>[]) p.userId: p.points,
    };
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.eveningTable,
                  style: LammaType.titleLg.copyWith(color: c.textPrimary),
                ),
              ),
              Text(
                evening.isOver
                    ? l10n.eveningOver
                    : l10n.eveningGameOf(
                        (evening.idx + 1).clamp(1, evening.games.length),
                        evening.games.length,
                      ),
                style: LammaType.labelLg.copyWith(color: c.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: LammaSpace.md),
          _GamesRow(evening: evening),
          for (final (i, row) in evening.table.indexed) ...[
            const SizedBox(height: LammaSpace.sm),
            StaggerIn(
              key: ValueKey('evening-${row.userId}'),
              index: i,
              child: _Row(row: row, gained: gained[row.userId] ?? 0, isMe: row.userId == myId),
            ),
          ],
          if (evening.awaitsNext) ...[
            const SizedBox(height: LammaSpace.md),
            Divider(height: 1, thickness: 1, color: c.hairline),
            const SizedBox(height: LammaSpace.md),
            _Next(evening: evening, isHost: isHost),
          ],
        ],
      ),
    );
  }
}

/// The four games in order: a tick on what was played, a ring on what is on.
class _GamesRow extends StatelessWidget {
  const _GamesRow({required this.evening});

  final Evening evening;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, g) in evening.games.indexed) ...[
          if (i > 0) const SizedBox(width: LammaSpace.xs),
          Expanded(
            child: Opacity(
              opacity: i <= evening.idx || g.isOver ? 1 : 0.45,
              child: Column(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.surfaceRaised,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: i == evening.idx
                            ? c.saffron
                            : (g.places?.isNotEmpty ?? false)
                            ? c.correct
                            : c.hairline,
                        width: 2,
                      ),
                    ),
                    child: LammaEmoji(g.game?.emoji ?? eveningEmoji, size: 28),
                  ),
                  const SizedBox(height: LammaSpace.xs),
                  Text(
                    g.places?.isEmpty ?? false ? l10n.eveningSkipped : (g.game?.title(l10n) ?? ''),
                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.row, required this.gained, required this.isMe});

  final EveningRow row;

  /// What the last game added.
  final int gained;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        SizedBox(
          width: 32,
          child: row.place <= 3 && row.points > 0
              ? LammaEmoji(const ['🥇', '🥈', '🥉'][row.place - 1], size: 24)
              : Text(
                  '${row.place}',
                  style: LammaType.statMd.copyWith(color: c.textSecondary),
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                ),
        ),
        const SizedBox(width: LammaSpace.sm),
        UserAvatar(userId: row.userId, name: row.name, imageUrl: row.avatarUrl, size: 32),
        const SizedBox(width: LammaSpace.sm),
        Expanded(
          child: Text(
            row.name,
            style: LammaType.titleMd.copyWith(color: isMe ? c.saffronText : c.textPrimary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (gained > 0) ...[
          Text(
            '+$gained',
            style: LammaType.statMd.copyWith(color: c.correct),
            textDirection: TextDirection.ltr,
          ),
          const SizedBox(width: LammaSpace.md),
        ],
        CountUp(
          value: row.points,
          style: LammaType.statLg.copyWith(color: c.textPrimary),
          duration: Motion.slow,
        ),
      ],
    );
  }
}

/// The seconds to [until], a server time in milliseconds.
class SecondsLeft extends ConsumerStatefulWidget {
  const SecondsLeft({required this.until, super.key, this.style});

  final int until;
  final TextStyle? style;

  @override
  ConsumerState<SecondsLeft> createState() => _SecondsLeftState();
}

class _SecondsLeftState extends ConsumerState<SecondsLeft> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final offset = ref.read(gameSocketProvider)?.clockOffsetMs ?? 0;
    final ms = widget.until - offset - DateTime.now().millisecondsSinceEpoch;
    return Text(
      '${(ms / 1000).ceil().clamp(0, 999)}',
      style: widget.style,
      textDirection: TextDirection.ltr,
    );
  }
}

/// What the room plays next, and when.
class _Next extends StatelessWidget {
  const _Next({required this.evening, required this.isHost});

  final Evening evening;
  final bool isHost;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final game = evening.next?.game;
    final at = evening.nextAt;
    final line = switch (evening.waiting) {
      'not_enough_players' => l10n.eveningWaitPlayers,
      _ when evening.phase == EveningPhase.waiting && !isHost => l10n.eveningWaitHost,
      _ when at != null => l10n.eveningStartsIn,
      _ => null,
    };
    return Row(
      children: [
        LammaEmoji(game?.emoji ?? eveningEmoji, size: 32),
        const SizedBox(width: LammaSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (game != null)
                Text(
                  l10n.eveningNext(game.title(l10n)),
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                ),
              if (line != null)
                Text(line, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
            ],
          ),
        ),
        if (at != null && evening.phase == EveningPhase.between) ...[
          const SizedBox(width: LammaSpace.sm),
          SecondsLeft(
            until: at,
            style: LammaType.displaySm.copyWith(color: c.saffronText),
          ),
        ],
      ],
    );
  }
}

/// Under the page while a night is between its games, or over: the host's buttons, and the way
/// back to the room for everyone.
class EveningBar extends ConsumerStatefulWidget {
  const EveningBar({required this.roomId, super.key, this.onBack});

  final String roomId;

  /// Back to the lobby; null there.
  final VoidCallback? onBack;

  @override
  ConsumerState<EveningBar> createState() => _EveningBarState();
}

class _EveningBarState extends ConsumerState<EveningBar> {
  bool _busy = false;

  Future<void> _do(Future<AckErr<Map<String, dynamic>>?> Function(RoomController) action) async {
    setState(() => _busy = true);
    final err = await action(ref.read(roomControllerProvider(widget.roomId).notifier));
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) showToast(context, err.message.isEmpty ? err.code : err.message);
  }

  Future<void> _stop() async {
    final l10n = context.l10n;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(l10n.eveningStopConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.eveningStop)),
        ],
      ),
    );
    if (sure == true && mounted) await _do((room) => room.stopEvening());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final room = ref.watch(roomControllerProvider(widget.roomId));
    final evening = room.evening;
    if (evening == null) return const SizedBox.shrink();
    final back = widget.onBack;
    final buttons = [
      if (room.iAmHost && evening.awaitsNext) ...[
        LammaButton(
          label: l10n.eveningNow,
          icon: const Icon(LammaIcons.play),
          loading: _busy,
          onPressed: _busy ? null : () => unawaited(_do((r) => r.nextOfEvening())),
        ),
        LammaButton(
          label: l10n.eveningStop,
          kind: LammaButtonKind.ghost,
          size: LammaButtonSize.md,
          onPressed: _busy ? null : () => unawaited(_stop()),
        ),
      ] else if (room.iAmHost && evening.isOver)
        LammaButton(
          label: l10n.eveningAgain,
          icon: const Icon(LammaIcons.replay),
          loading: _busy,
          onPressed: _busy ? null : () => unawaited(_do((r) => r.startBoard(eveningModeRef))),
        ),
      if (back != null && (evening.isOver || !room.iAmHost))
        LammaButton(label: l10n.aflamBackToRoom, kind: LammaButtonKind.secondary, onPressed: back),
    ];
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          LammaSpace.gutter,
          LammaSpace.sm,
          LammaSpace.gutter,
          LammaSpace.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, b) in buttons.indexed) ...[
              if (i > 0) const SizedBox(height: LammaSpace.sm),
              b,
            ],
          ],
        ),
      ),
    );
  }
}

/// The picture of a night that is over, to send to whoever missed it.
class ShareEveningButton extends ConsumerWidget {
  const ShareEveningButton({required this.roomId, super.key});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ShareResultButton(
    onPressed: () {
      final evening = ref.read(roomControllerProvider(roomId)).evening;
      if (evening == null) return;
      unawaited(
        showShareResult(
          context,
          share: RanksShare(
            title: context.l10n.eveningTitle,
            emoji: eveningEmoji,
            rows: [
              for (final r in evening.table.take(ResultShare.maxRows))
                (place: r.place, name: r.name, score: r.points),
            ],
          ),
          link: () => roomInviteLink(ref, roomId),
        ),
      );
    },
  );
}
