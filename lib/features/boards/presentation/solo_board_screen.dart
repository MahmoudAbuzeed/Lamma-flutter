import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../dares/presentation/dare_widgets.dart';
import '../../games/domain/game.dart';
import '../../games/presentation/game_look.dart';
import '../../play/hud/play_hud.dart';
import '../../play/inputs/discrete_inputs.dart' show playFeedback;
import '../../play/presentation/results_screen.dart' show showBadgeUnlock;
import '../../progress/data/progress_repository.dart';
import '../../share/presentation/result_card.dart';
import '../data/solo_board_controller.dart';
import '../domain/board_models.dart';
import 'board_parts.dart';
import 'differences_board.dart';
import 'draw_board.dart';
import 'memory_board.dart';
import 'quick_eye_board.dart';

/// A game with no quiz, played alone: a count, the board, and how it went.
class SoloBoardScreen extends ConsumerStatefulWidget {
  const SoloBoardScreen({required this.game, super.key, this.dare, this.set});

  final GameKey game;

  /// The code of the dare this round belongs to.
  final String? dare;

  /// The extra set the game is dealt from; null is the game's own.
  final String? set;

  @override
  ConsumerState<SoloBoardScreen> createState() => _SoloBoardScreenState();
}

class _SoloBoardScreenState extends ConsumerState<SoloBoardScreen> {
  String? _missed;

  BoardKind get _kind => widget.game.board!;

  SoloBoardControllerProvider get _board =>
      soloBoardControllerProvider(_kind, dareCode: widget.dare, set: widget.set);

  SoloBoardController get _play => ref.read(_board.notifier);

  void _feel(BoardTap tap) {
    switch (tap) {
      case BoardTap.right:
        playFeedback(ref, true);
      // Two cards that do not go together are part of the game, not a mistake.
      case BoardTap.wrong when _kind == BoardKind.memory:
        ref.read(hapticsProvider).light();
      case BoardTap.wrong:
        playFeedback(ref, false);
      case BoardTap.open:
        ref.read(sfxServiceProvider).play(Sfx.tap, volume: 0.6);
        ref.read(hapticsProvider).tap();
      // The field says it is close.
      case BoardTap.close:
      case BoardTap.ignored:
        break;
    }
  }

  void _tapPicture(String symbol) {
    final tap = _play.tapPicture(symbol);
    if (tap != BoardTap.ignored) setState(() => _missed = tap == BoardTap.wrong ? symbol : null);
    _feel(tap);
  }

  /// A move the server judges. A call that failed changes nothing: the same tap works again.
  Future<void> _ask(Future<BoardTap> move) async {
    try {
      final tap = await move;
      if (mounted) _feel(tap);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// A name for the doodle on screen: what the server made of it, or null when it was not
  /// asked.
  Future<BoardTap?> _name(Future<BoardTap> sent) async {
    try {
      final tap = await sent;
      if (mounted) _feel(tap);
      return tap;
    } catch (e) {
      if (mounted) showError(context, e);
      return null;
    }
  }

  void _again() {
    setState(() => _missed = null);
    unawaited(_play.deal());
  }

  void _onStage(SoloStage? was, SoloStage now) {
    if (was == now) return;
    final sfx = ref.read(sfxServiceProvider);
    switch (now) {
      case SoloStage.playing:
        sfx.play(Sfx.go, volume: 0.5);
      case SoloStage.done:
        final r = ref.read(_board).result;
        final great = r != null && r.score > 0 && (r.record || r.correct == r.total);
        sfx.play(great ? Sfx.podium : Sfx.reveal);
        ref.read(hapticsProvider).heavy();
        ref
            .read(analyticsProvider)
            .track(
              'board_play',
              props: {'game': _kind.wire, 'score': r?.score ?? 0, 'record': r?.record ?? false},
            );
        if (great) ConfettiBurst.show(context, tier: ref.read(deviceTierProvider));
        Future<void>.delayed(const Duration(milliseconds: 1500), _showBadges);
      default:
        break;
    }
  }

  Future<void> _showBadges() async {
    if (!mounted) return;
    for (final b in ref.read(badgeUnlockQueueProvider.notifier).drain()) {
      if (!mounted) return;
      await showBadgeUnlock(context, b);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = _board;
    final s = ref.watch(provider);
    ref.listen(provider.select((s) => s.stage), _onStage);
    final result = s.result;
    return LammaScaffold(
      accent: context.colors.saffron,
      ambient: s.stage == SoloStage.done,
      appBar: LammaAppBar(title: widget.game.title(l10n)),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: context.motion.structure ? Motion.enter : Duration.zero,
          child: switch (s.stage) {
            SoloStage.dealing || SoloStage.scoring => const Center(
              key: ValueKey('wait'),
              child: Mascot(size: 120, mood: MascotMood.thinking),
            ),
            SoloStage.ready => _Ready(key: const ValueKey('ready'), game: widget.game),
            SoloStage.playing => _Playing(
              key: const ValueKey('playing'),
              s: s,
              missed: _missed,
              onPicture: _tapPicture,
              onPhoto: (x, y) => unawaited(_ask(_play.tapPhoto(x, y))),
              onCard: (i) => unawaited(_ask(_play.turnCard(i))),
              onType: (text) => unawaited(_name(_play.typeDoodle(text))),
              onName: (text) => _name(_play.sendDoodle(text)),
              onPass: () => unawaited(_play.passDoodle()),
            ),
            SoloStage.failed => Center(
              key: const ValueKey('failed'),
              child: EmptyState(
                mood: MascotMood.sad,
                title: describeError(context, s.error!),
                actionLabel: l10n.retry,
                onAction: () => unawaited(_play.retry()),
              ),
            ),
            SoloStage.done => _Result(
              key: const ValueKey('done'),
              game: widget.game,
              s: s,
              result: result!,
              playId: _play.playId,
              dare: widget.dare,
            ),
          },
        ),
      ),
      bottom: switch (s.stage) {
        SoloStage.playing when _kind == BoardKind.differences => _Bottom([
          LammaButton(
            label: l10n.diffGiveUp,
            kind: LammaButtonKind.secondary,
            size: LammaButtonSize.md,
            onPressed: () => unawaited(_play.finish()),
          ),
        ]),
        SoloStage.done => _Bottom([
          // A dare is played once.
          if (widget.dare == null)
            LammaButton(
              key: const ValueKey('board-again'),
              label: l10n.playAgain,
              icon: const Icon(LammaIcons.replay),
              onPressed: _again,
            ),
          LammaButton(
            label: l10n.done,
            kind: widget.dare == null ? LammaButtonKind.secondary : LammaButtonKind.primary,
            onPressed: () => context.canPop() ? context.pop() : context.go(Routes.home),
          ),
        ]),
        _ => null,
      },
    );
  }
}

class _Bottom extends StatelessWidget {
  const _Bottom(this.buttons);

  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => SafeArea(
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

/// Three, two, one, over the one line the player needs.
class _Ready extends StatefulWidget {
  const _Ready({required this.game, super.key});

  final GameKey game;

  @override
  State<_Ready> createState() => _ReadyState();
}

class _ReadyState extends State<_Ready> {
  int _left = SoloBoardController.count.inSeconds;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_left <= 1) {
        t.cancel();
      } else {
        setState(() => _left--);
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final step = widget.game.steps(context.l10n)[1];
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(LammaSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LammaEmoji(step.emoji, size: 64),
            const SizedBox(height: LammaSpace.md),
            Text(
              step.text,
              style: LammaType.titleLg.copyWith(color: c.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.lg),
            PopIn(
              key: ValueKey(_left),
              child: Text(
                '$_left',
                style: LammaType.displayXl.copyWith(color: c.saffronText),
                textDirection: TextDirection.ltr,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Playing extends StatelessWidget {
  const _Playing({
    required this.s,
    required this.missed,
    required this.onPicture,
    required this.onPhoto,
    required this.onCard,
    required this.onType,
    required this.onName,
    required this.onPass,
    super.key,
  });

  final SoloBoard s;
  final String? missed;
  final ValueChanged<String> onPicture;
  final void Function(double x, double y) onPhoto;
  final ValueChanged<int> onCard;
  final ValueChanged<String> onType;
  final Future<BoardTap?> Function(String text) onName;
  final VoidCallback onPass;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final board = s.board;
    final score = s.score;
    final Widget stage;
    final Widget side;
    final String line;
    var strong = false;
    final inHeader = board.kind == BoardKind.draw;
    switch (board.kind) {
      case BoardKind.quickEye:
        line = l10n.quickEyeFind;
        side = CountUp(
          value: score,
          style: LammaType.displayMd.copyWith(color: c.textPrimary),
          duration: Motion.snappy,
        );
        stage = QuickEyeBoard(
          cards: board.cards,
          round: board.round,
          shared: board.shared,
          missed: missed,
          onTap: onPicture,
        );
      case BoardKind.differences:
        line = l10n.diffLeft(board.total - board.found.length);
        side = DiffDots(total: board.total, found: board.found);
        stage = board.photo == null
            ? const SizedBox.shrink()
            : DifferencesBoard(photo: board.photo!, found: board.found, onTap: onPhoto);
      case BoardKind.memory:
        line = switch (board.pair) {
          false when board.open.length >= 2 => l10n.memoryNoPair,
          true when board.open.isEmpty => l10n.memoryPairMine,
          _ => l10n.memoryOpenTwo,
        };
        side = Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$score / ${board.total}',
              style: LammaType.statLg.copyWith(color: c.textPrimary),
              textDirection: TextDirection.ltr,
            ),
            Text(
              l10n.memoryTurns(s.turns),
              style: LammaType.labelMd.copyWith(color: c.textSecondary),
            ),
          ],
        );
        stage = MemoryBoard(table: board.table, open: board.open, pair: board.pair, onTap: onCard);
      case BoardKind.draw:
        final word = Localizations.localeOf(context).languageCode == 'en' ? s.word?.en : s.word?.ar;
        strong = (s.gained ?? 0) > 0;
        line = word == null
            ? l10n.drawWhat
            : strong
            ? l10n.drawGotIt(word)
            : l10n.drawItWas(word);
        side = Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            CountUp(
              value: score,
              style: LammaType.statLg.copyWith(color: c.textPrimary),
              duration: Motion.snappy,
            ),
            Text(
              '${board.round + 1} / ${s.doodles.length}',
              style: LammaType.labelMd.copyWith(color: c.textSecondary),
              textDirection: TextDirection.ltr,
            ),
          ],
        );
        stage = DoodleStage(s: s, onType: onType, onSend: onName, onPass: onPass);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
          child: Row(
            children: [
              if (s.limitMs != null)
                TimerRing(
                  deadline: s.endsAt,
                  totalMs: s.limitMs ?? 0,
                  // The controller keeps the time; the ring only shows it.
                  onExpired: () {},
                  size: 50,
                ),
              // A drawing needs all the height there is: its line goes up here.
              Expanded(
                child: inHeader ? BoardLine(text: line, strong: strong) : const SizedBox.shrink(),
              ),
              side,
            ],
          ),
        ),
        if (!inHeader) BoardLine(text: line, strong: strong),
        Expanded(
          child: FreezeVeil(until: board.frozenUntil, child: stage),
        ),
        const SizedBox(height: LammaSpace.sm),
      ],
    );
  }
}

class _Result extends ConsumerWidget {
  const _Result({
    required this.game,
    required this.s,
    required this.result,
    required this.playId,
    super.key,
    this.dare,
  });

  final GameKey game;
  final SoloBoard s;
  final BoardResult result;
  final String? playId;
  final String? dare;

  /// What happened, in the game's own count.
  String _how(L10n l10n) => switch (game.board!) {
    BoardKind.quickEye =>
      '${l10n.boardRight(result.correct)} · ${l10n.boardWrong(result.total - result.correct)}',
    BoardKind.differences => l10n.diffFoundOf(result.correct, result.total),
    BoardKind.memory => l10n.memoryTurns(result.turns ?? s.turns),
    BoardKind.draw => l10n.drawNamedOf(result.correct, result.total),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final pane = context.pane(game.hue);
    final isGuest = ref.watch(authControllerProvider.select((a) => a.isGuest));
    final best = result.previousBest;
    final record = result.record && result.score > 0;
    final photo = s.board.photo;
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        GlassPane(
          hue: game.hue,
          hero: true,
          radius: LammaRadius.xl,
          glowAt: const Alignment(0, -0.3),
          padding: const EdgeInsets.all(LammaSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Mascot(size: 88, mood: result.score > 0 ? MascotMood.celebrate : MascotMood.thinking),
              Center(
                child: CountUp(
                  value: result.score,
                  style: LammaType.displayXl.copyWith(color: pane.on),
                ),
              ),
              Text(
                l10n.boardPoints(result.score),
                style: LammaType.titleMd.copyWith(color: pane.onMuted),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: LammaSpace.sm),
              Text(
                _how(l10n),
                style: LammaType.titleLg.copyWith(color: pane.on),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: LammaSpace.sm),
              if (record)
                PopIn(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const LammaEmoji('🏆', size: LammaIconSize.lg),
                      const SizedBox(width: LammaSpace.xs),
                      Flexible(
                        child: Text(
                          l10n.newBest,
                          style: LammaType.titleLg.copyWith(color: pane.glow),
                        ),
                      ),
                    ],
                  ),
                )
              else if (best != null)
                Text(
                  l10n.boardBest(best),
                  style: LammaType.bodyMd.copyWith(color: pane.onMuted),
                  textAlign: TextAlign.center,
                ),
              if (result.xp > 0) ...[
                const SizedBox(height: LammaSpace.sm),
                Center(child: StatChip(StatKind.xp, '+${result.xp}', color: pane.on)),
              ],
            ],
          ),
        ),
        const SizedBox(height: LammaSpace.md),
        if (dare case final code?) ...[
          DareOutcomeCard(code: code),
          const SizedBox(height: LammaSpace.md),
        ],
        SendRound(
          playId: playId,
          board: true,
          canDare: result.canDare,
          share: () => BoardShare(
            title: game.title(l10n),
            emoji: game.emoji,
            score: result.score,
            line: _how(l10n),
          ),
        ),
        // Where the ones that were missed had been.
        if (photo != null) ...[
          const SizedBox(height: LammaSpace.md),
          SizedBox(
            height: (MediaQuery.sizeOf(context).width / photo.aspect * 2 + 40).clamp(0, 660),
            child: DifferencesBoard(photo: photo, found: s.board.found, spots: result.spots),
          ),
        ],
        if (s.credit != null) ...[
          const SizedBox(height: LammaSpace.md),
          Center(child: MediaCredit(credit: s.credit)),
        ],
        if (isGuest) ...[
          const SizedBox(height: LammaSpace.md),
          SignInBanner(body: l10n.guestNudge),
        ],
      ],
    );
  }
}
