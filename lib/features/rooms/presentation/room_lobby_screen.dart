import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/error_codes.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/socket/ack.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../aflam/domain/aflam_models.dart';
import '../../aflam/presentation/aflam_lobby_panel.dart';
import '../../boards/domain/board_models.dart';
import '../../boards/presentation/board_length_picker.dart';
import '../../call/data/call_controller.dart';
import '../../call/presentation/call_widgets.dart';
import '../../community/data/community_repository.dart';
import '../../community/presentation/community_widgets.dart';
import '../../games/data/games_repository.dart';
import '../../games/domain/game.dart';
import '../../games/presentation/game_sets.dart';
import '../../games/presentation/game_steps.dart';
import '../../home/presentation/widgets/home_widgets.dart';
import '../../match/domain/match_models.dart';
import '../../monetization/data/subscription_repository.dart';
import '../../monetization/presentation/paywall.dart';
import '../../monetization/presentation/premium_gate.dart';
import '../../monetization/presentation/premium_mark.dart';
import '../../nearby/data/nearby_memory.dart';
import '../../nearby/data/nearby_share.dart';
import '../../nearby/presentation/nearby_share_card.dart';
import '../../occasions/presentation/occasion_look.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/domain/mode.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../stickers/presentation/sticker_invite_sheet.dart';
import '../data/room_controller.dart';
import '../data/rooms_repository.dart';
import '../domain/evening.dart';
import '../domain/room_models.dart';
import 'evening_views.dart';
import 'game_setup.dart';
import 'invite_friends_sheet.dart';
import 'join_requests_sheet.dart';
import 'party_options.dart';
import 'pinned_rooms.dart';
import 'room_dress.dart';
import 'room_player_sheet.dart';
import 'room_reactions_view.dart';
import 'room_size_picker.dart';
import 'team_sides.dart';

/// Resolves a share link / code and lands in the lobby.
class RoomJoinScreen extends ConsumerStatefulWidget {
  const RoomJoinScreen({required this.code, super.key, this.inviteCode});

  final String code;
  final String? inviteCode;

  @override
  ConsumerState<RoomJoinScreen> createState() => _RoomJoinScreenState();
}

class _RoomJoinScreenState extends ConsumerState<RoomJoinScreen> {
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_resolve());
  }

  Future<void> _resolve() async {
    try {
      final state = await ref.read(roomsRepositoryProvider).byCode(widget.code);
      if (!mounted) return;
      context.pushReplacement(
        '${Routes.room(state.room.id)}?code=${widget.code}${widget.inviteCode == null ? '' : '&i=${widget.inviteCode}'}',
      );
    } catch (e) {
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LammaScaffold(
      appBar: const LammaAppBar(),
      body: Center(
        child: _error == null
            ? const Mascot(size: 120, mood: MascotMood.thinking)
            : Padding(
                padding: const EdgeInsets.all(LammaSpace.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Mascot(size: 110, mood: MascotMood.sad),
                    const SizedBox(height: LammaSpace.md),
                    Text(
                      describeError(context, _error!),
                      style: LammaType.bodyLg.copyWith(color: context.colors.textPrimary),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class RoomLobbyScreen extends ConsumerStatefulWidget {
  const RoomLobbyScreen({required this.roomId, super.key, this.code, this.inviteCode});

  final String roomId;
  final String? code;
  final String? inviteCode;

  @override
  ConsumerState<RoomLobbyScreen> createState() => _RoomLobbyScreenState();
}

class _RoomLobbyScreenState extends ConsumerState<RoomLobbyScreen> {
  /// How many players get a full row; a bigger room shows the rest as faces.
  static const int _rows = 12;

  bool _starting = false;

  /// The host's choices about the game, open under the quiz. They fold away in
  /// a new lobby, where the code is what the host is after, and open once the
  /// quiz is changed here, since they were made for the last one.
  bool _setupOpen = false;
  bool _left = false;

  /// The match whose screen sits on top of the lobby, if any.
  String? _openMatchId;

  RoomController get _room => ref.read(roomControllerProvider(widget.roomId).notifier);

  @override
  void initState() {
    super.initState();
    // Listened to here and not only watched in the page: under a match the page is paused, and a
    // room that fills up or closes then has to come off the air.
    ref.listenManual(nearbyShareProvider(widget.roomId), (_, _) {});
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // The others see this name in the lobby, the game and the call.
      if (!await ensureGuestName(context, ref)) {
        if (!mounted) return;
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(Routes.home);
        }
        return;
      }
      if (!mounted) return;
      final joined = await _room.join(code: widget.code, inviteCode: widget.inviteCode);
      // A room is when "your friend invited you" and "the game is starting" make sense.
      if (joined && mounted) await maybeAskForPush(context, ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final session = ref.watch(roomControllerProvider(widget.roomId));
    final myId = ref.watch(authControllerProvider.select((s) => s.user?.id));
    final callOff =
        !ref.watch(flagProvider(FlagKeys.voiceCalls)) ||
        ref.watch(callControllerProvider(widget.roomId).select((s) => s.status)) ==
            CallStatus.unavailable;
    ref
      ..listen(roomControllerProvider(widget.roomId).select((s) => s.matchId), (prev, next) {
        if (next != null && next != prev && mounted) unawaited(_openMatch(next));
      })
      ..listen(roomControllerProvider(widget.roomId).select((s) => s.status), (_, status) {
        // A room I have been in is not brought up again as one found nearby.
        if (status == RoomStatus.joined) {
          ref.read(settledRoomsProvider.notifier).add([widget.roomId]);
        }
        if ((status == RoomStatus.kicked || status == RoomStatus.closed) && mounted && !_left) {
          _left = true;
          _exitLobby();
        }
      })
      ..listen(socketStateProvider, (prev, next) {
        final up = next.value?.isConnected ?? false;
        final wasUp = prev?.value?.isConnected ?? false;
        if (up &&
            !wasUp &&
            ref.read(roomControllerProvider(widget.roomId)).status == RoomStatus.error) {
          _rejoin();
        }
      })
      ..listen(roomControllerProvider(widget.roomId).select((s) => s.mutedSeq), (_, _) {
        final who = ref.read(roomControllerProvider(widget.roomId)).mutedUserId;
        showToast(context, who == null ? l10n.everyoneMuted : l10n.mutedByHost);
      })
      // Loads the plan ahead of the settings sheet, which reads it once on opening.
      ..listen(entitlementsProvider, (_, _) {});
    final state = session.state;
    final room = state?.room;
    final modeRef = room?.settings.nextModeId;
    final aflam = modeRef == aflamModeRef;
    final evening = modeRef == eveningModeRef;
    // A game of the shelf: its pack and its mode are one thing, so nothing is picked here.
    final game = GameKey.of(modeRef);
    final teams =
        modeRef != null &&
        !aflam &&
        !evening &&
        game?.board == null &&
        (ref.watch(modeByRefProvider(modeRef)).value?.isTeams ?? false);
    final lobbyOn = ref.watch(flagProvider(FlagKeys.roomLobby));
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leaveRoom();
      },
      child: RoomDressScope(
        roomId: widget.roomId,
        child: ReactionLayer(
          roomId: widget.roomId,
          child: LammaScaffold(
            accent: c.coral,
            ambient: true,
            appBar: LammaAppBar(
              title: (room?.title?.isNotEmpty ?? false) ? room!.title : l10n.tabLive,
              actions: [
                if (session.iAmHost && room != null && !room.isPublic && lobbyOn)
                  JoinRequestsButton(roomId: widget.roomId),
                if (session.iAmHost && room != null) ...[
                  IconButton(
                    tooltip: l10n.roomSettings,
                    onPressed: () => _settingsSheet(context, room),
                    icon: const Icon(LammaIcons.tune),
                  ),
                ],
                if (room != null)
                  _RoomMenu(
                    isHost: session.iAmHost,
                    pinned: room.isPinned,
                    isOwner: room.ownerUserId == myId,
                    callOff: callOff,
                    onPick: (pick) => unawaited(_onMenu(pick, room)),
                  ),
              ],
            ),
            body: session.status == RoomStatus.joining || state == null || room == null
                ? Center(
                    child: session.status == RoomStatus.error
                        ? Padding(
                            padding: const EdgeInsets.all(LammaSpace.xl),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Mascot(size: 110, mood: MascotMood.sad),
                                const SizedBox(height: LammaSpace.md),
                                Text(
                                  _joinError(context, session),
                                  style: LammaType.bodyLg.copyWith(color: c.textPrimary),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: LammaSpace.lg),
                                LammaButton(
                                  label: l10n.retry,
                                  icon: const Icon(LammaIcons.refresh),
                                  expand: false,
                                  onPressed: _rejoin,
                                ),
                              ],
                            ),
                          )
                        : const Mascot(size: 120, mood: MascotMood.thinking),
                  )
                : ListView(
                    padding: const EdgeInsets.all(LammaSpace.gutter),
                    children: [
                      // A night that is over stays until the host picks something else.
                      if (session.evening case final night? when evening || !night.isOver) ...[
                        EveningCard(roomId: widget.roomId),
                        const SizedBox(height: LammaSpace.lg),
                      ],
                      RoomOccasionBanner(roomId: widget.roomId),
                      if (aflam)
                        const AflamLobbyHeader()
                      else if (evening)
                        EveningLobbyHeader(onChange: session.iAmHost ? _pickQuiz : null)
                      else if (game != null)
                        GameLobbyHeader(game: game, onChange: session.iAmHost ? _pickQuiz : null)
                      else
                        _PickedQuiz(
                          settings: room.settings,
                          isHost: session.iAmHost,
                          onPickQuiz: _pickQuiz,
                          onPatch: _patch,
                          setupOpen: _setupOpen,
                          onOpenSetup: () => setState(() => _setupOpen = true),
                        ),
                      const SizedBox(height: LammaSpace.lg),
                      StaggerIn(
                        index: 0,
                        child: _CodeCard(
                          roomId: widget.roomId,
                          code: room.code,
                          isPublic: room.isPublic,
                        ),
                      ),
                      const SizedBox(height: LammaSpace.md),
                      NearbyShareCard(roomId: widget.roomId),
                      if (room.isPinned || session.iAmHost) ...[
                        PinnedRoomCard(roomId: widget.roomId),
                        const SizedBox(height: LammaSpace.md),
                      ],
                      RoomBar(roomId: widget.roomId),
                      VideoStrip(roomId: widget.roomId, onParticipantTap: _openPlayer),
                      const SizedBox(height: LammaSpace.md),
                      if (session.rematchAt != null) ...[
                        GlowCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: LammaSpace.lg,
                            vertical: LammaSpace.md,
                          ),
                          child: Row(
                            children: [
                              Icon(LammaIcons.replay, size: LammaIconSize.md, color: c.saffronText),
                              const SizedBox(width: LammaSpace.sm),
                              Countdown(
                                until: session.rematchAt!.toUtc(),
                                style: LammaType.statLg.copyWith(color: c.saffronText),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: LammaSpace.md),
                      ],
                      GlowCard(
                        padding: const EdgeInsets.symmetric(vertical: LammaSpace.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      l10n.waitingForPlayers,
                                      style: LammaType.titleLg.copyWith(color: c.textPrimary),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (state.spectators.isNotEmpty) ...[
                                    Icon(
                                      LammaIcons.eye,
                                      size: LammaIconSize.sm,
                                      color: c.textMuted,
                                    ),
                                    const SizedBox(width: LammaSpace.xs),
                                    Text(
                                      '${state.spectators.length}',
                                      style: LammaType.statMd.copyWith(color: c.textMuted),
                                      textDirection: TextDirection.ltr,
                                    ),
                                    const SizedBox(width: LammaSpace.md),
                                  ],
                                  Icon(
                                    LammaIcons.users,
                                    size: LammaIconSize.sm,
                                    color: c.textSecondary,
                                  ),
                                  const SizedBox(width: LammaSpace.xs),
                                  Text(
                                    room.settings.maxPlayers == null
                                        ? '${state.players.length}'
                                        : '${state.players.length} / ${room.settings.maxPlayers}',
                                    style: LammaType.statMd.copyWith(color: c.textSecondary),
                                    textDirection: TextDirection.ltr,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: LammaSpace.sm),
                            for (final (i, p) in state.players.take(_rows).indexed)
                              StaggerIn(
                                index: i,
                                child: _PlayerRow(
                                  roomId: widget.roomId,
                                  player: p,
                                  isMe: p.userId == myId,
                                  onOpen: p.userId != myId ? () => _openPlayer(p.userId) : null,
                                ),
                              ),
                            if (state.players.length > _rows)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  LammaSpace.lg,
                                  LammaSpace.md,
                                  LammaSpace.lg,
                                  0,
                                ),
                                child: Wrap(
                                  spacing: LammaSpace.sm,
                                  runSpacing: LammaSpace.md,
                                  children: [
                                    for (final p in state.players.skip(_rows))
                                      _PlayerAvatar(
                                        roomId: widget.roomId,
                                        player: p,
                                        isMe: p.userId == myId,
                                        onOpen: p.userId != myId
                                            ? () => _openPlayer(p.userId)
                                            : null,
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (aflam)
                        AflamLobbyPanel(
                          roomId: widget.roomId,
                          state: state,
                          myId: myId,
                          onPatch: _patch,
                        )
                      else ...[
                        if (teams) ...[
                          const SizedBox(height: LammaSpace.lg),
                          TeamSides(
                            roomId: widget.roomId,
                            state: state,
                            myId: myId,
                            captains: true,
                          ),
                        ],
                        if (game?.board case final board? when session.iAmHost) ...[
                          const SizedBox(height: LammaSpace.lg),
                          BoardLengthPicker(
                            game: game!,
                            board: board,
                            value: BoardLength.fromWire(room.settings.nextBoardLength),
                            onChanged: (l) => _patch({'nextBoardLength': l.wire}),
                          ),
                        ],
                        if (game != null)
                          _LobbySets(
                            game: game,
                            onPatch: session.iAmHost ? _patch : null,
                            settings: room.settings,
                          ),
                        if (evening) ...[
                          const SizedBox(height: LammaSpace.lg),
                          const EveningSteps(),
                        ] else if (game != null) ...[
                          const SizedBox(height: LammaSpace.lg),
                          GameSteps(
                            game: game,
                            room: true,
                            length: BoardLength.fromWire(room.settings.nextBoardLength),
                            sayLength: game.board == null || !session.iAmHost,
                            roundSize:
                                ref
                                    .watch(gamesProvider)
                                    .value
                                    ?.where((g) => g.game == game)
                                    .firstOrNull
                                    ?.roundSize ??
                                10,
                          ),
                        ]
                        // The host reads it where they pick the mode, while that is open.
                        else if (!(session.iAmHost && _setupOpen))
                          _HowToPlay(settings: room.settings),
                      ],
                    ],
                  ),
            bottom: state == null || room == null || session.status == RoomStatus.joining
                ? null
                // Between two games of a night the host goes on with it or ends it.
                : session.iAmHost && (session.evening?.awaitsNext ?? false)
                ? EveningBar(roomId: widget.roomId)
                : SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        LammaSpace.gutter,
                        LammaSpace.sm,
                        LammaSpace.gutter,
                        LammaSpace.sm,
                      ),
                      child: session.iAmHost
                          ? (aflam
                                ? _AflamStartButton(
                                    blocker: aflamBlocker(state),
                                    starting: _starting,
                                    onStart: _start,
                                  )
                                : _StartButton(
                                    settings: room.settings,
                                    others: state.players.where((p) => p.userId != myId).length,
                                    teamsReady: !teams || state.teamsCanStart,
                                    starting: _starting,
                                    onStart: _start,
                                  ))
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Mascot(size: 40, mood: MascotMood.idle),
                                const SizedBox(width: LammaSpace.sm),
                                Flexible(
                                  child: Text(
                                    l10n.waitingForHost,
                                    style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  /// Out of the room, and back to where the lobby was opened from.
  ///
  /// The lobby goes at once: the server's ack can take seconds on a poor
  /// connection, and a lobby that stays up after "leave" reads as stuck.
  void _leaveRoom() {
    if (_left) return;
    _left = true;
    final container = ProviderScope.containerOf(context, listen: false);
    // The room is no longer one of mine (a room I hosted has a new host).
    unawaited(_room.leave().whenComplete(() => container.invalidate(myRoomsProvider)));
    _exitLobby();
  }

  /// An invite link can open the lobby with nothing under it.
  void _exitLobby() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.home);
    }
  }

  /// Opens the match over the lobby and, when a party ends, does what the
  /// player chose there: another game, a new pack, or out of the room.
  ///
  /// A new pack is only picked here. The host starts it from the lobby, where
  /// the game's length and timer are set, since they were chosen for the last
  /// pack.
  Future<void> _openMatch(String matchId) async {
    final settings = ref.read(roomControllerProvider(widget.roomId)).state?.room.settings;
    final modeRef = settings?.nextModeId;
    final aflam = modeRef == aflamModeRef;
    final party =
        !aflam &&
        modeRef != null &&
        modeRef != eveningModeRef &&
        (modeRef == 'party' || (ref.read(modeByRefProvider(modeRef)).value?.isParty ?? false));
    // A rematch can start while the last game's winner is still on screen:
    // that screen goes, so leaving the new game lands in the lobby.
    if (_openMatchId != null) GoRouter.of(context).pop();
    _openMatchId = matchId;
    final exit = await context.push<MatchExit>(
      Routes.roomMatch(matchId, roomId: widget.roomId, party: party, aflam: aflam),
    );
    if (!mounted) return;
    if (_openMatchId == matchId) _openMatchId = null;
    switch (exit) {
      case MatchExit.quit:
        _leaveRoom();
      case MatchExit.again:
        if (ref.read(roomControllerProvider(widget.roomId)).iAmHost) await _start();
      case MatchExit.change:
        if (ref.read(roomControllerProvider(widget.roomId)).iAmHost) await _pickQuiz();
      case MatchExit.endedByHost:
        if (!ref.read(roomControllerProvider(widget.roomId)).iAmHost) {
          showToast(context, context.l10n.gameEndedByHost);
        }
      case null:
        break;
    }
  }

  /// The host changes something about the next game; false when the server
  /// refused it.
  Future<bool> _patch(Map<String, dynamic> patch) async {
    final err = await _room.updateSettings(patch);
    if (err != null && mounted) showToast(context, err.message.isEmpty ? err.code : err.message);
    return err == null;
  }

  void _rejoin() => _room.join(code: widget.code, inviteCode: widget.inviteCode);

  /// The server's localized message, or our own copy for transport failures
  /// (socket not up yet, no ack in time).
  static String _joinError(BuildContext context, RoomSession session) {
    final l10n = context.l10n;
    final err = session.error;
    if (err is AckErr && err.message.isNotEmpty) return err.message;
    return switch (session.lastErrorCode) {
      'NOT_READY' || 'NOT_CONNECTED' || 'TIMEOUT' => l10n.errorNetwork,
      _ => l10n.errorGeneric,
    };
  }

  /// The host picks the next game's quiz. The mode stays when the new quiz has it, and
  /// the choices open under the quiz, so it can be changed right there.
  ///
  /// An auto-rematch counting down replays the last quiz, and would start it
  /// under the picker: it is turned off while the host picks, and back on
  /// after, so the games after this one rematch again.
  Future<void> _pickQuiz() async {
    final session = ref.read(roomControllerProvider(widget.roomId));
    final current = session.state?.room.settings;
    final party = current?.tableParty ?? false;
    final paused = session.rematchAt != null && (current?.autoRematch ?? false);
    if (paused) await _room.updateSettings({'autoRematch': false});
    if (!mounted) return;
    final card = await context.push<QuizCard>(party ? Routes.partyQuizPicker : Routes.quizPicker);
    if (!mounted) return;
    if (card == null) {
      if (paused) await _patch({'autoRematch': true});
      return;
    }
    var modes = const <Mode>[];
    try {
      modes = await ref.read(roomModesProvider(format: card.format.wire).future);
    } on ApiException {
      // The mode stays as it is; the server has the last word at the start.
    }
    if (!mounted) return;
    final settings = ref.read(roomControllerProvider(widget.roomId)).state?.room.settings;
    final saved = await _patch({
      ...packPatch(card, modes, settings),
      if (paused) 'autoRematch': true,
    });
    if (saved && mounted) setState(() => _setupOpen = true);
  }

  Future<void> _startAflam(RoomSettings s) async {
    setState(() => _starting = true);
    final err = await _room.startAflam(
      targetScore: s.nextTargetScore,
      actSeconds: s.nextActSeconds,
      difficulty: s.nextDifficulty,
    );
    if (mounted) {
      setState(() => _starting = false);
      if (err != null) showToast(context, err.message.isEmpty ? err.code : err.message);
    }
    ref
        .read(analyticsProvider)
        .track(
          'aflam_start',
          props: {
            'roomId': widget.roomId,
            'targetScore': s.nextTargetScore ?? aflamDefaultTarget,
            'actSeconds': s.nextActSeconds ?? aflamDefaultActSeconds,
          },
        );
  }

  /// A game with no quiz, or a night of them: its length is the room's, set above.
  Future<void> _startBoard(String game) async {
    setState(() => _starting = true);
    final err = await _room.startBoard(game);
    ref.read(analyticsProvider).track('game_start', props: {'roomId': widget.roomId, 'game': game});
    if (!mounted) return;
    setState(() => _starting = false);
    if (err?.code == ErrorCodes.premiumRequired) {
      unawaited(offerPremium(context, ref));
    } else if (err != null) {
      showToast(context, err.message.isEmpty ? err.code : err.message);
    }
  }

  Future<void> _start() async {
    final s = ref.read(roomControllerProvider(widget.roomId)).state?.room.settings;
    if (s != null && s.nextModeId == aflamModeRef) {
      await _startAflam(s);
      return;
    }
    if (s?.nextModeId case final ref?
        when ref == eveningModeRef || GameKey.of(ref)?.board != null) {
      await _startBoard(ref);
      return;
    }
    if (s?.nextQuizId == null || s?.nextModeId == null) return;
    setState(() => _starting = true);
    // A party picked before the table flow existed still starts as one, and
    // from the settings, so a rematch plays the same game.
    final party =
        s!.nextModeId == 'party' ||
        (ref.read(modeByRefProvider(s.nextModeId!)).value?.isParty ?? false);
    if (party && !s.tableParty) await _room.updateSettings(tablePartySettings());
    // A room made before its mode had the host's seconds: what the lobby shows is played.
    // A game of the shelf keeps its own time.
    if (!party && s.nextItemSeconds == null && GameKey.of(s.nextModeId) == null) {
      final mode = ref.read(modeByRefProvider(s.nextModeId!)).value;
      if (mode != null && mode.timesQuestions) {
        await _room.updateSettings({'nextItemSeconds': ItemSecondsOption.initial});
      }
    }
    final err = await _room.start(
      quizId: s.nextQuizId!,
      modeRef: s.nextModeId!,
      difficulty: s.nextDifficulty,
    );
    if (mounted) {
      setState(() => _starting = false);
      if (err?.code == ErrorCodes.premiumRequired) {
        // The host's plan opens a premium pack for the room; nobody else is asked.
        unawaited(offerPremium(context, ref));
      } else if (err != null) {
        showToast(context, err.message.isEmpty ? err.code : err.message);
      }
    }
    ref
        .read(analyticsProvider)
        .track(
          'party_start',
          props: {'roomId': widget.roomId, 'difficulty': s.nextDifficulty ?? 'MEDIUM'},
        );
  }

  Future<void> _onMenu(_RoomMenuItem pick, Room room) async {
    switch (pick) {
      case _RoomMenuItem.mute:
        await _muteAll();
      case _RoomMenuItem.report:
        await showReportSheet(context, target: ReportTarget.room, targetId: widget.roomId);
      case _RoomMenuItem.close:
        await _confirmClose(pinned: room.isPinned);
      case _RoomMenuItem.rename:
        final name = await showRoomNameSheet(
          context,
          title: context.l10n.renameRoom,
          action: context.l10n.save,
          initial: room.title ?? '',
        );
        if (name != null) await _try(() => _room.rename(name));
      case _RoomMenuItem.unpin:
        if (await confirmDropRoom(context, mine: true)) await _try(_room.unpin);
      case _RoomMenuItem.forget:
        if (await confirmDropRoom(context, mine: false)) await _try(_room.forget);
    }
  }

  Future<void> _try(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _confirmClose({required bool pinned}) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.closeRoomConfirm),
        content: pinned ? Text(l10n.closePinnedRoomNote) : null,
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.closeRoom)),
        ],
      ),
    );
    if (ok == true) await _room.close();
  }

  Future<void> _muteAll() async {
    try {
      await ref.read(roomsRepositoryProvider).livekitMute(widget.roomId);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _openPlayer(String userId) =>
      unawaited(showRoomPlayerSheet(context, ref, roomId: widget.roomId, userId: userId));

  void _settingsSheet(BuildContext context, Room room) {
    var s = room.settings;
    // The plan caps the room size; a bigger value answers ROOM_SIZE_PLAN. While
    // the plan is unknown, a room that already has no limit keeps offering it.
    final plan = ref.read(entitlementsProvider).value;
    final planMax = plan != null ? plan.maxPlayers : (s.maxPlayers == null ? null : maxRoomSeats);
    s = s.copyWith(maxPlayers: roomSizeWithin(s.maxPlayers, planMax));
    final videoFlag = ref.read(flagProvider(FlagKeys.videoRooms));
    // A public room is always on the home list; only a private one has the choice.
    final listable = !room.isPublic && ref.read(flagProvider(FlagKeys.roomLobby));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final l10n = ctx.l10n;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(LammaSpace.gutter),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.roomSettings,
                    style: LammaType.displaySm.copyWith(color: ctx.colors.textPrimary),
                  ),
                  const SizedBox(height: LammaSpace.md),
                  RowGroup(
                    children: [
                      RoomSizeRow(
                        size: s.maxPlayers,
                        planMax: planMax,
                        launchPerk: plan?.isLaunchPerk(Capability.biggerRooms) ?? false,
                        onUpgrade: ref.read(storeOpenProvider)
                            ? () => showPaywall(context, ref, source: PaywallSource.roomSize)
                            : null,
                      ),
                      RoomSizeSlider(
                        size: s.maxPlayers,
                        planMax: planMax,
                        onChanged: (v) => setSheet(() => s = s.copyWith(maxPlayers: v)),
                      ),
                      if (videoFlag)
                        room.isPublic || s.maxPlayers == null
                            ? LammaListRow(
                                icon: LammaIcons.videoOff,
                                title: l10n.videoCalls,
                                subtitle: room.isPublic
                                    ? l10n.videoPublicHint
                                    : l10n.videoUnlimitedHint,
                                trailing: const Switch(value: false, onChanged: null),
                              )
                            : LammaSwitchRow(
                                icon: LammaIcons.video,
                                title: l10n.videoCalls,
                                value: s.videoEnabled,
                                onChanged: (v) => setSheet(() => s = s.copyWith(videoEnabled: v)),
                              ),
                      LammaSwitchRow(
                        icon: LammaIcons.signIn,
                        title: l10n.lateJoin,
                        value: s.allowLateJoin,
                        onChanged: (v) => setSheet(() => s = s.copyWith(allowLateJoin: v)),
                      ),
                      LammaSwitchRow(
                        icon: LammaIcons.replay,
                        title: l10n.autoRematch,
                        value: s.autoRematch,
                        onChanged: (v) => setSheet(() => s = s.copyWith(autoRematch: v)),
                      ),
                      if (ref.read(flagProvider(FlagKeys.reactions)))
                        LammaSwitchRow(
                          icon: LammaIcons.confetti,
                          title: l10n.reactSetting,
                          subtitle: l10n.reactSettingHint,
                          value: s.reactions,
                          onChanged: (v) => setSheet(() => s = s.copyWith(reactions: v)),
                        ),
                      if (listable)
                        LammaSwitchRow(
                          icon: LammaIcons.home,
                          title: l10n.showOnHome,
                          subtitle: l10n.showOnHomeHint,
                          value: s.listed,
                          onChanged: (v) => setSheet(() => s = s.copyWith(listed: v)),
                        ),
                    ],
                  ),
                  const SizedBox(height: LammaSpace.md),
                  LammaButton(
                    label: l10n.save,
                    size: LammaButtonSize.md,
                    onPressed: () async {
                      final err = await _room.updateSettings({
                        'maxPlayers': s.maxPlayers,
                        if (!room.isPublic && s.maxPlayers != null) 'videoEnabled': s.videoEnabled,
                        'allowLateJoin': s.allowLateJoin,
                        'autoRematch': s.autoRematch,
                        if (ref.read(flagProvider(FlagKeys.reactions))) 'reactions': s.reactions,
                        if (listable) 'listed': s.listed,
                      });
                      if (ctx.mounted) {
                        if (err != null) showToast(ctx, err.message);
                        Navigator.pop(ctx);
                      }
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

enum _RoomMenuItem { mute, rename, unpin, forget, report, close }

/// What the room's game is played with: the host picks, and the others read which extra set
/// it is when it is one.
class _LobbySets extends ConsumerWidget {
  const _LobbySets({required this.game, required this.settings, required this.onPatch});

  final GameKey game;
  final RoomSettings settings;

  /// Null for everyone but the host.
  final Future<bool> Function(Map<String, dynamic>)? onPatch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ref.watch(gamesProvider).value?.where((g) => g.game == game).firstOrNull;
    final sets = entry?.setsFor(inRoom: true) ?? const <GameSet>[];
    final picked = entry?.setOf(quizId: settings.nextQuizId, setKey: settings.nextGameSet);
    final patch = onPatch;
    final Widget child;
    if (patch != null && sets.isNotEmpty) {
      child = GameSetPicker(
        sets: sets,
        selected: picked,
        onChanged: (s) => unawaited(patch(GameSet.roomPatch(entry!, s))),
      );
    } else if (picked != null) {
      child = Row(
        children: [
          const PremiumMark(locked: false),
          const SizedBox(width: LammaSpace.sm),
          Expanded(
            child: Text(
              picked.name,
              style: LammaType.titleMd.copyWith(color: context.colors.textPrimary),
            ),
          ),
        ],
      );
    } else {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: LammaSpace.lg),
      child: child,
    );
  }
}

/// What a player can do about the room itself. A pinned room is its owner's: whoever runs it
/// while they are away has no say in its name or its end.
class _RoomMenu extends StatelessWidget {
  const _RoomMenu({
    required this.isHost,
    required this.pinned,
    required this.isOwner,
    required this.callOff,
    required this.onPick,
  });

  final bool isHost;
  final bool pinned;
  final bool isOwner;
  final bool callOff;
  final ValueChanged<_RoomMenuItem> onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final inCharge = pinned ? isOwner : isHost;
    final items = [
      if (isHost && !callOff) (_RoomMenuItem.mute, LammaIcons.micOff, l10n.muteAll),
      if (inCharge) (_RoomMenuItem.rename, LammaIcons.edit, l10n.renameRoom),
      if (pinned && isOwner) (_RoomMenuItem.unpin, LammaIcons.pinOff, l10n.unpinRoom),
      if (pinned && !isOwner) (_RoomMenuItem.forget, LammaIcons.pinOff, l10n.forgetRoom),
      if (!isHost) (_RoomMenuItem.report, LammaIcons.flag, l10n.reportRoom),
      if (inCharge) (_RoomMenuItem.close, LammaIcons.close, l10n.closeRoom),
    ];
    return PopupMenuButton<_RoomMenuItem>(
      onSelected: onPick,
      itemBuilder: (_) => [
        for (final (value, icon, label) in items)
          PopupMenuItem(
            value: value,
            child: ListTile(
              leading: Icon(
                icon,
                color: value == _RoomMenuItem.close ? context.colors.wrong : null,
              ),
              title: Text(label),
            ),
          ),
      ],
    );
  }
}

/// The lobby's one lit pane: the room code and the ways to bring people in.
class _CodeCard extends ConsumerWidget {
  const _CodeCard({required this.roomId, required this.code, required this.isPublic});

  final String roomId;
  final String code;
  final bool isPublic;

  static const PaneHue _hue = PaneHue.ruby;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final pane = context.pane(_hue);
    return GlassPane(
      hue: _hue,
      hero: true,
      radius: LammaRadius.xl,
      padding: const EdgeInsets.all(LammaSpace.lg + LammaSpace.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.roomCode,
                  style: LammaType.labelLg.copyWith(color: pane.onMuted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DecoratedBox(
                decoration: ShapeDecoration(color: pane.onFaint, shape: const StadiumBorder()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: LammaSpace.sm + 2,
                    vertical: LammaSpace.xs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isPublic ? LammaIcons.globe : LammaIcons.lock,
                        size: LammaIconSize.xs,
                        color: pane.onMuted,
                      ),
                      const SizedBox(width: LammaSpace.xs),
                      Text(
                        isPublic ? l10n.roomPublic : l10n.roomPrivate,
                        style: LammaType.labelMd.copyWith(color: pane.on),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: LammaSpace.sm),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    code,
                    style: LammaType.displayLg.copyWith(color: pane.on, letterSpacing: 4),
                    textDirection: TextDirection.ltr,
                    maxLines: 1,
                  ),
                ),
              ),
              const SizedBox(width: LammaSpace.md),
              const LammaEmoji('🎉', size: 56),
            ],
          ),
          const SizedBox(height: LammaSpace.md),
          Wrap(
            spacing: LammaSpace.sm,
            runSpacing: LammaSpace.sm,
            children: [
              _PaneAction(
                pane: pane,
                icon: LammaIcons.copy,
                label: l10n.copyCode,
                onTap: () {
                  Clipboard.setData(ClipboardData(text: code));
                  showToast(context, l10n.codeCopied);
                },
              ),
              _PaneAction(
                pane: pane,
                icon: LammaIcons.chat,
                label: l10n.whatsapp,
                onTap: () => shareRoomInvite(ref, roomId, whatsapp: true),
              ),
              _PaneAction(
                pane: pane,
                icon: LammaIcons.sticker,
                label: l10n.whatsappSticker,
                onTap: () => showStickerInviteSheet(context, roomId: roomId),
              ),
              _PaneAction(
                pane: pane,
                icon: LammaIcons.share,
                tooltip: l10n.shareLink,
                onTap: () => shareRoomInvite(ref, roomId),
              ),
            ],
          ),
          const SizedBox(height: LammaSpace.md),
          LammaButton(
            label: l10n.inviteFriends,
            icon: const Icon(LammaIcons.userAdd),
            kind: LammaButtonKind.accent,
            size: LammaButtonSize.md,
            onPressed: () => showInviteFriendsSheet(context, roomId: roomId),
          ),
        ],
      ),
    );
  }
}

/// A secondary action on the code pane: a frosted capsule in the pane's own ink.
class _PaneAction extends StatelessWidget {
  const _PaneAction({
    required this.pane,
    required this.icon,
    required this.onTap,
    this.label,
    this.tooltip,
  }) : assert(label != null || tooltip != null, 'An action needs a label or a tooltip');

  final PanePalette pane;
  final IconData icon;
  final VoidCallback onTap;
  final String? label;

  /// Names an icon-only action.
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final capsule = Squishy(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md),
        decoration: ShapeDecoration(color: pane.onFaint, shape: const StadiumBorder()),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: LammaIconSize.md, color: pane.on),
            if (label != null) ...[
              const SizedBox(width: LammaSpace.sm),
              Flexible(
                child: Text(
                  label!,
                  style: LammaType.labelLg.copyWith(color: pane.on),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return tooltip == null ? capsule : Tooltip(message: tooltip, child: capsule);
  }
}

/// The room's quiz, the first thing in the lobby, with how the next game is
/// set up in a line under it. The host changes the quiz from the tile or the
/// Change button, and taps that line to set the mode, the game's length and
/// the rest right there ([setupOpen]); everyone else only reads it.
class _PickedQuiz extends ConsumerWidget {
  const _PickedQuiz({
    required this.settings,
    required this.isHost,
    required this.onPickQuiz,
    required this.onPatch,
    required this.setupOpen,
    required this.onOpenSetup,
  });

  final RoomSettings settings;
  final bool isHost;
  final VoidCallback onPickQuiz;
  final ValueChanged<Map<String, dynamic>> onPatch;
  final bool setupOpen;
  final VoidCallback onOpenSetup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final quizId = settings.nextQuizId;
    if (quizId == null) {
      return isHost
          ? LammaButton(
              label: l10n.pickQuiz,
              icon: const Icon(LammaIcons.category),
              kind: LammaButtonKind.secondary,
              onPressed: onPickQuiz,
            )
          : Center(
              child: Text(
                l10n.hostChoosing,
                style: LammaType.bodyMd.copyWith(color: c.textSecondary),
              ),
            );
    }
    final detail = ref.watch(quizDetailProvider(quizId)).value;
    final card = detail?.card;
    if (card == null) {
      return const Padding(
        padding: EdgeInsets.all(LammaSpace.lg),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final modeRef = settings.nextModeId;
    final mode = modeRef == null ? null : ref.watch(modeByRefProvider(modeRef)).value;
    final setsUp = isHost && setupOpen;
    final summary = GameSummary(settings: settings, quizItems: card.itemCount, mode: mode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuizCardTile(card: card, horizontal: true, onTap: isHost ? onPickQuiz : null),
        const SizedBox(height: LammaSpace.sm),
        // On a narrow phone the button goes under the line instead of squeezing it.
        Wrap(
          alignment: setsUp ? WrapAlignment.end : WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: LammaSpace.sm,
          runSpacing: LammaSpace.sm,
          children: [
            if (!isHost)
              summary
            else if (!setupOpen)
              Squishy(
                onTap: onOpenSetup,
                semanticLabel: l10n.gameLengthEdit,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: summary),
                    const SizedBox(width: LammaSpace.xs),
                    Icon(LammaIcons.chevronDown, size: LammaIconSize.md, color: c.textSecondary),
                  ],
                ),
              ),
            if (isHost)
              LammaButton(
                label: l10n.changeQuiz,
                icon: const Icon(LammaIcons.swap),
                kind: LammaButtonKind.secondary,
                size: LammaButtonSize.md,
                expand: false,
                onPressed: onPickQuiz,
              ),
          ],
        ),
        if (setsUp) ...[
          const SizedBox(height: LammaSpace.md),
          GameSetup(detail: detail!, settings: settings, onPatch: onPatch),
        ],
      ],
    );
  }
}

/// Under the players: how the picked mode is played, for everyone to read.
class _HowToPlay extends ConsumerWidget {
  const _HowToPlay({required this.settings});

  final RoomSettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final modeRef = settings.nextModeId;
    if (settings.nextQuizId == null || modeRef == null) return const SizedBox.shrink();
    final mode = ref.watch(modeByRefProvider(modeRef)).value;
    if (mode?.isParty ?? modeRef == 'party') {
      return Padding(
        padding: const EdgeInsets.only(top: LammaSpace.lg),
        child: GlowCard(
          padding: const EdgeInsets.all(LammaSpace.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LammaIcons.gavel, size: LammaIconSize.md, color: c.saffronText),
              const SizedBox(width: LammaSpace.sm),
              Expanded(
                child: Text(
                  context.l10n.partyRulesHint,
                  style: LammaType.bodyMd.copyWith(color: c.textPrimary),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (mode == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: LammaSpace.lg),
      child: RoomModeExplainer(mode: mode, settings: settings),
    );
  }
}

class _StartButton extends ConsumerWidget {
  const _StartButton({
    required this.settings,
    required this.others,
    required this.teamsReady,
    required this.starting,
    required this.onStart,
  });

  final RoomSettings settings;
  final int others;

  /// Each side of a Teams game has someone, or will once the server deals the rest.
  final bool teamsReady;
  final bool starting;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final modeRef = settings.nextModeId;
    final evening = modeRef == eveningModeRef;
    // A game on a board has no quiz to pick, and neither has a night of games.
    final board = evening || GameKey.of(modeRef)?.board != null;
    final picked = board || (settings.nextQuizId != null && modeRef != null);
    final party =
        modeRef != null &&
        !board &&
        (ref.watch(modeByRefProvider(modeRef)).value?.isParty ?? modeRef == 'party');
    // A party is played against someone, whoever hosts it, and so is a race on one board.
    final enough = !(party || board) || others > 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LammaButton(
          label: party
              ? l10n.startParty
              : evening
              ? l10n.eveningStart
              : l10n.play,
          icon: const Icon(LammaIcons.play),
          loading: starting,
          onPressed: picked && enough && teamsReady && !starting ? onStart : null,
        ),
        if (picked && !(enough && teamsReady)) ...[
          const SizedBox(height: LammaSpace.xs),
          Text(
            enough ? l10n.teamsNeedBoth : l10n.needOnePlayer,
            style: LammaType.labelMd.copyWith(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}

/// The host's start button for Aflam, with what is still missing under it.
class _AflamStartButton extends StatelessWidget {
  const _AflamStartButton({required this.blocker, required this.starting, required this.onStart});

  final AflamBlocker? blocker;
  final bool starting;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LammaButton(
          label: l10n.aflamStart,
          icon: const Icon(LammaIcons.play),
          loading: starting,
          onPressed: blocker == null && !starting ? onStart : null,
        ),
        if (blocker != null) ...[
          const SizedBox(height: LammaSpace.xs),
          Text(
            switch (blocker!) {
              AflamBlocker.video => l10n.aflamNeedVideo,
              AflamBlocker.players => l10n.aflamNeedPlayers,
            },
            style: LammaType.labelMd.copyWith(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}

/// One player in the lobby's list: who they are, whether they host, whether
/// they are in the call, and whether they are here right now.
class _PlayerRow extends ConsumerWidget {
  const _PlayerRow({required this.roomId, required this.player, required this.isMe, this.onOpen});

  final String roomId;
  final RoomPlayer player;
  final bool isMe;

  /// Opens what I can do about this player (none for me).
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final media = ref.watch(roomControllerProvider(roomId).select((s) => s.media[player.userId]));
    final inCall = media?.inCall ?? false;
    return Squishy(
      enabled: onOpen != null,
      onTap: onOpen,
      onLongPress: onOpen,
      pressedScale: 0.98,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: LammaSpace.sm, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm, vertical: LammaSpace.sm),
        decoration: isMe
            ? ShapeDecoration(
                color: c.coin.withValues(alpha: c.coin.a * 0.16),
                shape: LammaShape.squircle(LammaRadius.md),
              )
            : null,
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                SpeakingRing(
                  roomId: roomId,
                  userId: player.userId,
                  child: UserAvatar(
                    userId: player.userId,
                    name: player.name,
                    imageUrl: player.avatarUrl,
                    size: 40,
                  ),
                ),
                if (player.isHost)
                  const PositionedDirectional(
                    top: -LammaSpace.md,
                    end: -LammaSpace.xs,
                    child: LammaEmoji('👑', size: LammaIconSize.md + 2),
                  ),
              ],
            ),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Text(
                player.name,
                style: LammaType.titleMd.copyWith(color: c.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (inCall) ...[
              Icon(
                media!.mic ? LammaIcons.headset : LammaIcons.micOff,
                size: LammaIconSize.md,
                color: media.mic ? c.textSecondary : c.wrong,
              ),
              const SizedBox(width: LammaSpace.md),
            ],
            Icon(
              player.connected ? LammaIcons.checkCircle : LammaIcons.hourglass,
              size: LammaIconSize.lg,
              color: player.connected ? c.correct : c.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

class _PlayerAvatar extends ConsumerWidget {
  const _PlayerAvatar({
    required this.roomId,
    required this.player,
    required this.isMe,
    this.onOpen,
  });

  final String roomId;
  final RoomPlayer player;
  final bool isMe;

  /// Opens what I can do about this player (none for me).
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final media = ref.watch(roomControllerProvider(roomId).select((s) => s.media[player.userId]));
    return Squishy(
      enabled: onOpen != null,
      onTap: onOpen,
      onLongPress: onOpen,
      child: SizedBox(
        width: 72,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                SpeakingRing(
                  roomId: roomId,
                  userId: player.userId,
                  child: UserAvatar(
                    userId: player.userId,
                    name: player.name,
                    imageUrl: player.avatarUrl,
                    size: 56,
                  ),
                ),
                if (player.isHost)
                  const PositionedDirectional(
                    top: -LammaSpace.sm,
                    end: -LammaSpace.xs,
                    child: LammaEmoji('👑', size: LammaIconSize.lg),
                  ),
                if (media?.inCall ?? false)
                  PositionedDirectional(
                    top: -LammaSpace.xs,
                    start: -LammaSpace.xs,
                    child: Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: ShapeDecoration(
                        color: c.surface,
                        shape: CircleBorder(side: BorderSide(color: c.hairline)),
                      ),
                      child: Icon(
                        media!.mic ? LammaIcons.headset : LammaIcons.micOff,
                        size: LammaIconSize.xs,
                        color: media.mic ? c.textSecondary : c.wrong,
                      ),
                    ),
                  ),
                PositionedDirectional(
                  bottom: 2,
                  end: 6,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: player.connected ? c.correct : c.textMuted,
                      border: Border.all(color: c.surface, width: 2),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: LammaSpace.xs),
            Text(
              player.name,
              style: LammaType.labelMd.copyWith(color: isMe ? c.saffronText : c.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
