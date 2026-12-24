import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../call/data/call_controller.dart';
import '../../call/presentation/call_widgets.dart';
import '../../call/presentation/stage_video.dart';
import '../../match/data/match_controller.dart';
import '../../match/domain/match_models.dart';
import '../../match/presentation/match_widgets.dart';
import '../../rooms/presentation/team_look.dart';
import '../domain/aflam_models.dart';
import 'aflam_format.dart';
import 'aflam_match_view.dart';
import 'aflam_pick_view.dart' show ActorCameraPrompt;
import 'aflam_signals_sheet.dart';

/// AFLAM_ACT: the actor's camera is the screen. Under it, what this player
/// does with the turn: the actor reads the title and marks it said, a
/// teammate guesses, the side that named it watches with the title in hand,
/// and anyone else just watches.
class AflamActView extends ConsumerStatefulWidget {
  const AflamActView({required this.matchId, required this.roomId, super.key});

  final String matchId;
  final String? roomId;

  @override
  ConsumerState<AflamActView> createState() => _AflamActViewState();
}

class _AflamActViewState extends ConsumerState<AflamActView> {
  /// Flips the screen from "reading" to "acting" when the reading time ends.
  Timer? _prepTimer;
  bool _prep = false;

  static const double _facesHeight = 360;

  /// Under this height (a small phone with the keyboard up) a guesser keeps the
  /// hint and the field, and the stage the rest.
  static const double _shortHeight = 260;

  @override
  void initState() {
    super.initState();
    _armPrep();
  }

  @override
  void dispose() {
    _prepTimer?.cancel();
    super.dispose();
  }

  void _armPrep() {
    _prepTimer?.cancel();
    final s = ref.read(matchControllerProvider(widget.matchId));
    final started = aflamLocalTime(ref, s.phase.startedAt);
    final prepMs = s.aflam?.prepMs ?? 0;
    final left = started == null || s.phaseKind != MatchPhase.aflamAct
        ? Duration.zero
        : started.add(Duration(milliseconds: prepMs)).difference(DateTime.now());
    _prep = left > Duration.zero;
    if (_prep) {
      _prepTimer = Timer(left, () {
        if (mounted) setState(() => _prep = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final room = widget.roomId;
    final provider = matchControllerProvider(widget.matchId);
    ref.listen(provider.select((s) => (s.phase.phaseSeq, s.aflam?.prepMs)), (_, _) {
      setState(_armPrep);
    });
    final v = ref.watch(
      provider.select(
        (s) => (
          part: s.aflamPart,
          actorId: s.aflam?.actorUserId,
          actor: s.standingOf(s.aflam?.actorUserId ?? '')?.name ?? '',
          team: s.aflam?.team,
        ),
      ),
    );
    final actorId = v.actorId;
    final isActor = v.part == AflamPart.actor;
    final frame = v.team == null ? null : teamColor(context, v.team!);
    return LayoutBuilder(
      builder: (context, box) {
        // The keyboard is up: the stage keeps the room the faces would take.
        final faces = box.maxHeight >= _facesHeight;
        return Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm),
                child: DecoratedBox(
                  // The side on stage frames the picture in its colour.
                  decoration: ShapeDecoration(
                    shape: LammaShape.squircle(
                      LammaRadius.lg + context.feel.radiusBoost + 3,
                      side: BorderSide(color: frame ?? Colors.transparent, width: 3),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (room == null || actorId == null)
                          _StageEmpty(name: v.actor, roomId: null, isActor: isActor)
                        else
                          StageVideo(
                            roomId: room,
                            userId: actorId,
                            placeholder: _StageEmpty(name: v.actor, roomId: room, isActor: isActor),
                          ),
                        PositionedDirectional(
                          top: LammaSpace.sm,
                          start: LammaSpace.sm,
                          end: LammaSpace.sm,
                          child: Row(
                            children: [
                              Flexible(child: _StageTag(text: v.actor)),
                              const Spacer(),
                              if (_prep && !isActor)
                                _StageTag(text: l10n.aflamActorReading(v.actor)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (room != null && faces)
              VideoStrip(roomId: room, compact: true, exceptUserId: actorId),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                LammaSpace.gutter,
                LammaSpace.sm,
                LammaSpace.gutter,
                LammaSpace.xs,
              ),
              child: switch (v.part) {
                AflamPart.actor => _ActorPanel(matchId: widget.matchId, prep: _prep),
                AflamPart.guesser => _GuesserPanel(
                  matchId: widget.matchId,
                  short: box.maxHeight < _shortHeight,
                ),
                AflamPart.picker => _WatcherPanel(matchId: widget.matchId, knowsTitle: true),
                AflamPart.watcher => _WatcherPanel(matchId: widget.matchId, knowsTitle: false),
              },
            ),
          ],
        );
      },
    );
  }
}

/// A short label over the picture.
class _StageTag extends StatelessWidget {
  const _StageTag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.xs),
    decoration: ShapeDecoration(
      color: LammaPanes.ink.withValues(alpha: 0.6),
      shape: const StadiumBorder(),
    ),
    child: Text(
      text,
      style: LammaType.labelLg.copyWith(color: LammaPanes.cream),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

/// The stage with no picture on it: who should be there, and the way to fix
/// it for whoever can (the actor turns the camera on, a viewer joins the call).
class _StageEmpty extends ConsumerWidget {
  const _StageEmpty({required this.name, required this.roomId, required this.isActor});

  final String name;
  final String? roomId;
  final bool isActor;

  static const double _shortHeight = 210;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final room = roomId;
    final status = room == null
        ? CallStatus.unavailable
        : ref.watch(callControllerProvider(room).select((s) => s.status));
    final inCall = status == CallStatus.connected;
    return LayoutBuilder(
      builder: (context, box) {
        // Little is left of the stage under the keyboard: the words alone, and the call
        // bar under the stage has the button.
        final short = box.maxHeight < _shortHeight;
        return Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(short ? LammaSpace.sm : LammaSpace.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!short) ...[
                  const LammaEmoji('🎭', size: 56),
                  const SizedBox(height: LammaSpace.md),
                ],
                if (isActor && room != null)
                  ActorCameraPrompt(roomId: room, onDark: true)
                else ...[
                  Text(
                    inCall || room == null ? l10n.aflamStageNoVideo(name) : l10n.aflamStageJoinCall,
                    style: LammaType.bodyLg.copyWith(color: LammaPanes.cream),
                    textAlign: TextAlign.center,
                  ),
                  if (!short && !inCall && room != null && status != CallStatus.unavailable) ...[
                    const SizedBox(height: LammaSpace.sm),
                    LammaButton(
                      label: l10n.joinVoice,
                      icon: const Icon(LammaIcons.headset),
                      kind: LammaButtonKind.accent,
                      size: LammaButtonSize.md,
                      expand: false,
                      loading: status == CallStatus.connecting,
                      onPressed: () => ref.read(callControllerProvider(room).notifier).connect(),
                    ),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A title with what it is, as the actor and the side that named it see it.
class _TitlePlate extends StatelessWidget {
  const _TitlePlate({required this.caption, required this.secret});

  final String caption;
  final AflamSecret? secret;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final s = secret;
    return GlowCard(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
      child: Row(
        children: [
          LammaEmoji(aflamKindEmoji(s?.kind), size: LammaIconSize.xl),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(caption, style: LammaType.labelMd.copyWith(color: c.textSecondary)),
                if (s == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: LammaSpace.xs),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: c.textMuted),
                    ),
                  )
                else ...[
                  Text(
                    s.title,
                    style: LammaType.displaySm.copyWith(color: c.textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    aflamKindLine(l10n, s.kind, s.origin),
                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The actor: the title, the reminder that the microphone is held, and the
/// two ways to end the turn.
class _ActorPanel extends ConsumerStatefulWidget {
  const _ActorPanel({required this.matchId, required this.prep});

  final String matchId;
  final bool prep;

  @override
  ConsumerState<_ActorPanel> createState() => _ActorPanelState();
}

class _ActorPanelState extends ConsumerState<_ActorPanel> {
  bool _busy = false;

  MatchController get _match => ref.read(matchControllerProvider(widget.matchId).notifier);

  Future<void> _run(Future<Object?> Function() send) async {
    if (_busy) return;
    setState(() => _busy = true);
    await send();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pass() async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.aflamPassConfirm),
        content: Text(l10n.aflamPassBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.aflamPass)),
        ],
      ),
    );
    if (ok == true && mounted) await _run(_match.aflamPass);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final secret = ref.watch(
      matchControllerProvider(widget.matchId).select((s) => s.aflam?.secret),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TitlePlate(
          caption: widget.prep ? l10n.aflamReadTitle : l10n.aflamYourTitle,
          secret: secret,
        ),
        const SizedBox(height: LammaSpace.xs),
        Row(
          children: [
            Icon(LammaIcons.micOff, size: LammaIconSize.sm, color: c.textMuted),
            const SizedBox(width: LammaSpace.xs),
            Expanded(
              child: Text(
                widget.prep ? l10n.aflamMicOff : l10n.aflamActNow,
                style: LammaType.labelMd.copyWith(color: c.textSecondary),
              ),
            ),
            TextButton(
              onPressed: () => showAflamSignalsSheet(context),
              child: Text(l10n.aflamSignals),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: LammaButton(
                label: l10n.aflamGotIt,
                icon: const Icon(LammaIcons.checkCircle),
                loading: _busy,
                onPressed: _busy ? null : () => _run(_match.aflamCorrect),
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            Expanded(
              child: LammaButton(
                label: l10n.aflamPass,
                kind: LammaButtonKind.secondary,
                onPressed: _busy ? null : _pass,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A teammate of the actor: what is known about the title, a field for a
/// guess, and the guesses that were not it.
class _GuesserPanel extends ConsumerStatefulWidget {
  const _GuesserPanel({required this.matchId, required this.short});

  final String matchId;

  /// The hint and the field alone.
  final bool short;

  @override
  ConsumerState<_GuesserPanel> createState() => _GuesserPanelState();
}

class _GuesserPanelState extends ConsumerState<_GuesserPanel> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _shake = ShakeController();
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _shake.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final guess = _text.text.trim();
    if (guess.isEmpty || _busy) return;
    setState(() => _busy = true);
    final ack = await ref.read(matchControllerProvider(widget.matchId).notifier).aflamGuess(guess);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (ack.status) {
      case 'wrong':
        _text.clear();
        _shake.shake();
        unawaited(ref.read(sfxServiceProvider).play(Sfx.wrong, volume: 0.5));
        ref.read(hapticsProvider).wrong();
        _focus.requestFocus();
      case 'refused':
        showToastShort(context, context.l10n.aflamGuessRefused);
      case 'correct' || 'late' || 'not_guesser':
        _text.clear();
      default:
        showToastShort(context, context.l10n.errorGeneric);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _HintStrip(matchId: widget.matchId, lead: widget.short ? null : l10n.aflamGuessOrSay),
        const SizedBox(height: LammaSpace.sm),
        Shake(
          controller: _shake,
          child: LammaTextField(
            label: l10n.aflamGuessHint,
            controller: _text,
            focusNode: _focus,
            maxLength: 60,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            suffix: IconButton(
              tooltip: l10n.aflamGuessSend,
              onPressed: _busy ? null : _send,
              icon: const Icon(LammaIcons.send),
            ),
          ),
        ),
        if (!widget.short) _Guesses(matchId: widget.matchId),
      ],
    );
  }
}

/// Someone who is not guessing: the side that named the title sees it; a
/// spectator and a late joiner see what the guessers see.
class _WatcherPanel extends ConsumerWidget {
  const _WatcherPanel({required this.matchId, required this.knowsTitle});

  final String matchId;
  final bool knowsTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final secret = knowsTitle
        ? ref.watch(matchControllerProvider(matchId).select((s) => s.aflam?.secret))
        : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (knowsTitle)
          _TitlePlate(caption: l10n.aflamTheirTitle, secret: secret)
        else
          _HintStrip(matchId: matchId),
        _Guesses(matchId: matchId),
      ],
    );
  }
}

/// «فيلم · عربي · 3 كلمات»: what the server lets the guessers know.
class _HintStrip extends ConsumerWidget {
  const _HintStrip({required this.matchId, this.lead});

  final String matchId;

  /// A line before the hint (how to answer).
  final String? lead;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final hint = ref.watch(matchControllerProvider(matchId).select((s) => s.aflam?.hint));
    if (hint == null && lead == null) return const SizedBox.shrink();
    return Row(
      children: [
        if (hint != null) ...[
          LammaEmoji(aflamKindEmoji(hint.kind), size: LammaIconSize.lg),
          const SizedBox(width: LammaSpace.sm),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hint != null)
                Text(
                  aflamHintLine(l10n, hint),
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                ),
              if (lead != null)
                Text(lead!, style: LammaType.labelMd.copyWith(color: c.textSecondary)),
            ],
          ),
        ),
      ],
    );
  }
}

/// The last guesses that were not it, newest first, in one scrolling line.
class _Guesses extends ConsumerWidget {
  const _Guesses({required this.matchId});

  final String matchId;

  static const _shown = 8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final v = ref.watch(
      matchControllerProvider(
        matchId,
      ).select((s) => (guesses: s.aflam?.guesses ?? const <AflamGuess>[], standings: s.standings)),
    );
    if (v.guesses.isEmpty) return const SizedBox.shrink();
    final names = {for (final p in v.standings) p.userId: p.name};
    final recent = v.guesses.reversed.take(_shown).toList();
    return Padding(
      padding: const EdgeInsets.only(top: LammaSpace.sm),
      child: Semantics(
        label: l10n.aflamWrongGuesses,
        child: SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: recent.length,
            separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.sm),
            itemBuilder: (context, i) {
              final g = recent[i];
              final who = names[g.userId];
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md),
                alignment: Alignment.center,
                decoration: ShapeDecoration(color: c.wrongSoft, shape: const StadiumBorder()),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LammaIcons.close, size: LammaIconSize.xs, color: c.wrong),
                    const SizedBox(width: LammaSpace.xs),
                    Text(
                      who == null || who.isEmpty ? g.text : '$who: ${g.text}',
                      style: LammaType.labelLg.copyWith(color: c.textPrimary),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
