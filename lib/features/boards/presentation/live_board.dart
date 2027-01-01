import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/widgets/widgets.dart';
import '../../match/data/match_controller.dart';
import '../../match/domain/match_models.dart';
import '../../play/inputs/discrete_inputs.dart' show playFeedback;
import '../domain/board_models.dart';
import 'board_parts.dart';
import 'differences_board.dart';
import 'memory_board.dart';
import 'quick_eye_board.dart';

/// The seats of a board game, the same on every phone: a player keeps one colour through it.
List<String> boardSeats(List<Standing> standings) => [for (final s in standings) s.userId]..sort();

/// A game with no quiz in a room: a line that says what to do, and the board everyone plays
/// on. It stays on screen from one board to the next.
class LiveBoard extends ConsumerStatefulWidget {
  const LiveBoard({
    required this.matchId,
    required this.m,
    required this.myId,
    super.key,
    this.endsAt,
  });

  final String matchId;
  final LiveMatchState m;
  final String myId;

  /// When the board's time is up, on this phone's clock.
  final DateTime? endsAt;

  @override
  ConsumerState<LiveBoard> createState() => _LiveBoardState();
}

class _LiveBoardState extends ConsumerState<LiveBoard> {
  String? _missed;
  Timer? _uncover;

  /// Photos come up together: they are under a cover until the play time starts.
  DateTime? get _opensAt {
    final b = widget.m.board;
    final end = widget.endsAt;
    return b == null || end == null || b.readyMs <= 0 || b.ended
        ? null
        : end.subtract(Duration(milliseconds: widget.m.itemTimeMs));
  }

  bool get _covered => _opensAt?.isAfter(DateTime.now()) ?? false;

  @override
  void initState() {
    super.initState();
    _armCover();
  }

  @override
  void didUpdateWidget(LiveBoard old) {
    super.didUpdateWidget(old);
    if (old.m.board?.round != widget.m.board?.round) _missed = null;
    if (old.endsAt != widget.endsAt) _armCover();
  }

  void _armCover() {
    _uncover?.cancel();
    final wait = _opensAt?.difference(DateTime.now());
    if (wait == null || wait.isNegative) return;
    _uncover = Timer(wait + const Duration(milliseconds: 1), () {
      if (!mounted) return;
      setState(() {});
      ref.read(sfxServiceProvider).play(Sfx.go, volume: 0.5);
    });
  }

  @override
  void dispose() {
    _uncover?.cancel();
    super.dispose();
  }

  Future<String> _move(Map<String, dynamic> move) =>
      ref.read(matchControllerProvider(widget.matchId).notifier).boardMove(move);

  Future<void> _tapPicture(String symbol) async {
    setState(() => _missed = null);
    final status = await _move({'symbol': symbol});
    if (!mounted) return;
    if (status == 'wrong') {
      setState(() => _missed = symbol);
      playFeedback(ref, false);
    }
  }

  Future<void> _tapPhoto(double x, double y) async {
    final status = await _move({'x': x, 'y': y});
    if (mounted && status == 'wrong') playFeedback(ref, false);
  }

  Future<void> _turn(int card) async {
    ref.read(hapticsProvider).tap();
    await _move({'card': card});
  }

  /// What the others do is heard too, more quietly than one's own.
  void _hear(BoardView? was, BoardView? now) {
    if (was == null || now == null) return;
    void mineOrTheirs(String? userId) {
      if (userId == widget.myId) {
        playFeedback(ref, true);
      } else {
        ref.read(sfxServiceProvider).play(Sfx.correctShort, volume: 0.5);
      }
    }

    switch (now.kind) {
      case BoardKind.quickEye:
        if (now.ended && !was.ended) {
          if (now.winner == null) {
            ref.read(sfxServiceProvider).play(Sfx.timerEnd, volume: 0.5);
          } else {
            mineOrTheirs(now.winner);
          }
        }
      case BoardKind.differences:
        if (now.round == was.round && now.found.length > was.found.length) {
          mineOrTheirs(now.found.last.userId);
        }
      case BoardKind.memory:
        if (now.ended && !was.ended) {
          if (now.pair ?? false) {
            mineOrTheirs(was.turn);
          } else if (now.pair != null && was.turn == widget.myId) {
            ref.read(hapticsProvider).light();
          }
        } else if (now.open.length > was.open.length) {
          ref.read(sfxServiceProvider).play(Sfx.tap, volume: 0.6);
        }
    }
  }

  String _nameOf(String? userId) => widget.m.standingOf(userId ?? '')?.name ?? '';

  @override
  Widget build(BuildContext context) {
    ref.listen<BoardView?>(matchControllerProvider(widget.matchId).select((s) => s.board), _hear);
    final l10n = context.l10n;
    final c = context.colors;
    final m = widget.m;
    final board = m.board;
    if (board == null || board.round < 0) {
      return const Center(child: Mascot(size: 100, mood: MascotMood.thinking));
    }
    final plays = !m.spectating && m.phaseKind == MatchPhase.boardPlay;
    final seats = boardSeats(m.standings);
    Color colorOf(String? userId) => seatColor(context, seats.indexOf(userId ?? ''));
    final myId = widget.myId;

    final Widget line;
    final Widget stage;
    switch (board.kind) {
      case BoardKind.quickEye:
        final won = board.ended;
        final mine = won && board.winner == myId;
        line = BoardLine(
          text: won
              ? eyeOutcome(l10n, mine: mine, winner: _nameOf(board.winner))
              : l10n.quickEyeFind,
          strong: mine,
          leading: mine ? const LammaEmoji('🎯', size: LammaIconSize.lg) : null,
        );
        stage = QuickEyeBoard(
          cards: board.cards,
          round: board.round,
          shared: won ? board.shared : null,
          missed: _missed,
          onTap: plays ? _tapPicture : null,
        );
      case BoardKind.differences:
        final left = board.total - board.found.length;
        line = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BoardLine(
              text: _covered
                  ? l10n.diffGetReady
                  : left == 0
                  ? l10n.diffAllFound
                  : board.ended
                  ? l10n.diffMissed(left)
                  : l10n.diffLeft(left),
            ),
            DiffDots(total: board.total, found: board.found, colorOf: colorOf),
            const SizedBox(height: LammaSpace.sm),
          ],
        );
        stage = board.photo == null
            ? const SizedBox.shrink()
            : DifferencesBoard(
                photo: board.photo!,
                found: board.found,
                spots: board.spots,
                covered: _covered,
                colorOf: colorOf,
                onTap: plays ? _tapPhoto : null,
              );
      case BoardKind.memory:
        final turn = board.turn;
        final mine = turn == myId;
        line = BoardLine(
          text: board.ended
              ? switch (board.pair) {
                  true => mine ? l10n.memoryPairMine : l10n.memoryPairOf(_nameOf(turn)),
                  false => l10n.memoryNoPair,
                  null => l10n.timeUp,
                }
              : mine
              ? l10n.memoryYourTurn
              : l10n.memoryTurnOf(_nameOf(turn)),
          strong: mine && (!board.ended || (board.pair ?? false)),
          leading: turn == null
              ? null
              : DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: colorOf(turn), width: 3),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: UserAvatar(
                      name: _nameOf(turn),
                      imageUrl: m.standingOf(turn)?.avatarUrl,
                      size: 30,
                    ),
                  ),
                ),
        );
        stage = MemoryBoard(
          table: board.table,
          open: board.open,
          pair: board.ended ? board.pair : null,
          colorOf: colorOf,
          onTap: plays && mine ? _turn : null,
        );
    }
    return ColoredBox(
      color: c.canvas.withValues(alpha: 0),
      child: Column(
        children: [
          line,
          Expanded(
            child: FreezeVeil(until: board.frozenUntil, child: stage),
          ),
          const SizedBox(height: LammaSpace.sm),
        ],
      ),
    );
  }
}
