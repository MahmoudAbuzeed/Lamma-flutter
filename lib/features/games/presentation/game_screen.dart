import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/app_mode/app_mode_controller.dart';
import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../rooms/data/rooms_repository.dart';
import '../data/games_repository.dart';
import '../domain/game.dart';
import 'game_demo.dart';
import 'game_look.dart';
import 'game_sets.dart';
import 'game_steps.dart';

/// A game's own page: what it is, how it is played in three steps, and the two ways in, alone
/// or in a room with friends. The side of Home the player came from leads.
class GameScreen extends ConsumerStatefulWidget {
  const GameScreen({required this.game, super.key});

  final GameKey game;

  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends ConsumerState<GameScreen> {
  bool _making = false;

  /// The extra set picked, by key; null is the game's own.
  String? _setKey;

  static const double _shortBelow = 700;

  void _playAlone(GameEntry entry) {
    final set = _setOf(entry);
    final quizId = set?.quizId ?? entry.quizId;
    unawaited(
      context.push(
        quizId == null
            ? Routes.gamePlay(widget.game.wire, set: set?.key)
            : Routes.play(quizId, entry.mode.slug),
      ),
    );
  }

  GameSet? _setOf(GameEntry entry) => entry.sets.where((s) => s.key == _setKey).firstOrNull;

  /// A room made to play this game: its lobby says how it is played and has the code to
  /// share, and the host starts it from there.
  Future<void> _playWithFriends(GameEntry entry) async {
    if (_making) return;
    if (!await ensureGuestName(context, ref) || !mounted) return;
    setState(() => _making = true);
    try {
      final state = await ref
          .read(roomsRepositoryProvider)
          .create(
            lang: ref.read(localeControllerProvider).wire,
            settings: {
              'nextQuizId': ?entry.quizId,
              'nextModeId': entry.mode.slug,
              if (_setOf(entry) case final set?) ...GameSet.roomPatch(entry, set),
            },
          );
      ref
        ..invalidate(myRoomsProvider)
        ..read(analyticsProvider).track('game_room', props: {'game': widget.game.wire});
      if (mounted) unawaited(context.push(Routes.room(state.room.id)));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _making = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final game = widget.game;
    final shelf = ref.watch(gamesProvider);
    final entry = shelf.value?.where((e) => e.game == game).firstOrNull;
    final roomsOn = ref.watch(flagProvider(FlagKeys.rooms));
    final party = ref.watch(effectiveAppModeProvider) == AppMode.party;
    final pane = context.pane(game.hue);
    // On a small phone the steps have to show before the buttons: the picture gives way.
    final short = MediaQuery.sizeOf(context).height < _shortBelow;

    final Widget body;
    if (entry == null) {
      body = shelf.isLoading
          ? const Center(child: Mascot(size: 120, mood: MascotMood.thinking))
          : Center(
              child: EmptyState(
                mood: MascotMood.sad,
                title: l10n.gameOff,
                actionLabel: l10n.retry,
                onAction: () => ref.invalidate(gamesProvider),
              ),
            );
    } else {
      body = ListView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        children: [
          GlassPane(
            hue: game.hue,
            hero: true,
            radius: LammaRadius.xl,
            glowAt: const Alignment(0, -0.3),
            padding: EdgeInsets.all(short ? LammaSpace.md : LammaSpace.lg + LammaSpace.xs),
            child: Column(
              children: [
                if (short)
                  SizedBox(
                    height: 72,
                    child: FittedBox(child: GameDemo(game: game)),
                  )
                else ...[
                  GameDemo(game: game),
                  const SizedBox(height: LammaSpace.md),
                  Text(
                    game.title(l10n),
                    style: LammaType.displayMd.copyWith(color: pane.on),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: LammaSpace.xs),
                Text(
                  game.line(l10n),
                  style: LammaType.bodyLg.copyWith(color: pane.onMuted),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          if (entry.sets.isNotEmpty) ...[
            const SizedBox(height: LammaSpace.lg),
            GameSetPicker(
              sets: entry.sets,
              selected: _setOf(entry),
              onChanged: (s) => setState(() => _setKey = s?.key),
            ),
          ],
          const SizedBox(height: LammaSpace.lg),
          GameSteps(game: game, roundSize: entry.roundSize),
        ],
      );
    }

    // Words somebody draws for the others are not a round to play alone.
    final set = entry == null ? null : _setOf(entry);
    final alone = (entry?.solo ?? false) && (set?.solo ?? true);
    final friends = (entry?.room ?? false) && (set?.room ?? true) && roomsOn;
    Widget aloneButton({required bool lead}) => LammaButton(
      key: const ValueKey('game-alone'),
      label: l10n.playSolo,
      icon: const Icon(LammaIcons.play),
      kind: lead ? LammaButtonKind.primary : LammaButtonKind.secondary,
      onPressed: () => _playAlone(entry!),
    );
    Widget friendsButton({required bool lead}) => LammaButton(
      key: const ValueKey('game-friends'),
      label: l10n.playWithFriends,
      icon: const Icon(LammaIcons.users),
      kind: lead ? LammaButtonKind.primary : LammaButtonKind.secondary,
      loading: _making,
      onPressed: _making ? null : () => _playWithFriends(entry!),
    );
    final buttons = [
      if (party && friends) friendsButton(lead: true),
      if (alone) aloneButton(lead: !(party && friends)),
      if (!party && friends) friendsButton(lead: !alone),
    ];
    return LammaScaffold(
      ambient: true,
      accent: c.saffron,
      // The name is said once: on the pane, or up here where the pane has no room for it.
      appBar: LammaAppBar(title: short || entry == null ? game.title(l10n) : null),
      body: body,
      bottom: buttons.isEmpty
          ? null
          : SafeArea(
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
            ),
    );
  }
}
