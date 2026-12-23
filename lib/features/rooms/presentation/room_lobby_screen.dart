import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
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
import '../../call/data/call_controller.dart';
import '../../call/presentation/call_widgets.dart';
import '../../community/data/community_repository.dart';
import '../../community/presentation/community_widgets.dart';
import '../../home/presentation/widgets/home_widgets.dart';
import '../../match/domain/match_models.dart';
import '../../monetization/data/subscription_repository.dart';
import '../../monetization/presentation/paywall.dart';
import '../../monetization/presentation/premium_gate.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/domain/mode.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../quiz/presentation/mode_explainer.dart';
import '../../quiz/presentation/quiz_detail_screen.dart';
import '../data/room_controller.dart';
import '../data/rooms_repository.dart';
import '../domain/room_models.dart';
import 'host_party_screen.dart';
import 'invite_friends_sheet.dart';
import 'join_requests_sheet.dart';
import 'party_options.dart';
import 'pinned_rooms.dart';
import 'room_player_sheet.dart';
import 'room_size_picker.dart';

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

  /// A party host's question count and timer, open under the quiz. They fold
  /// away in a new lobby, where the code is what the host is after, and open
  /// once the quiz is changed here, since both were chosen for the last one.
  bool _lengthOpen = false;
  bool _left = false;

  /// The match whose screen sits on top of the lobby, if any.
  String? _openMatchId;

  RoomController get _room => ref.read(roomControllerProvider(widget.roomId).notifier);

  @override
  void initState() {
    super.initState();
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
    final aflam = room?.settings.nextModeId == aflamModeRef;
    final lobbyOn = ref.watch(flagProvider(FlagKeys.roomLobby));
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leaveRoom();
      },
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
                  if (aflam)
                    const AflamLobbyHeader()
                  else
                    _PickedQuiz(
                      settings: room.settings,
                      isHost: session.iAmHost,
                      onPickQuiz: _pickQuiz,
                      onPatch: _patch,
                      lengthOpen: _lengthOpen,
                      onOpenLength: () => setState(() => _lengthOpen = true),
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
                  if (room.isPinned || session.iAmHost) ...[
                    PinnedRoomCard(roomId: widget.roomId),
                    const SizedBox(height: LammaSpace.md),
                  ],
                  CallBar(roomId: widget.roomId),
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
                                Icon(LammaIcons.eye, size: LammaIconSize.sm, color: c.textMuted),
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
                                    onOpen: p.userId != myId ? () => _openPlayer(p.userId) : null,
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
                  else
                    _GameOptions(
                      settings: room.settings,
                      isHost: session.iAmHost,
                      onPickMode: _pickMode,
                      onPatch: _patch,
                    ),
                ],
              ),
        bottom: state == null || room == null || session.status == RoomStatus.joining
            ? null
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

  /// A party mode is always played around the table in this app.
  Future<void> _pickMode(Mode mode) =>
      _patch({'nextModeId': mode.ref, if (mode.isParty) ...tablePartySettings()});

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

  /// The host picks the next game's quiz.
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
    final modes = await ref.read(modesProvider(format: card.format.wire).future);
    final mode = modes.where((m) => m.isParty).firstOrNull ?? modes.firstOrNull;
    final settings = ref.read(roomControllerProvider(widget.roomId)).state?.room.settings;
    final saved = await _patch({
      'nextQuizId': card.id,
      'nextModeId': ?mode?.ref,
      if (paused) 'autoRematch': true,
      if (mode?.isParty ?? false) ...{
        ...tablePartySettings(),
        // A count the new quiz cannot fill plays it whole.
        'nextItemCount': ItemCountOption.within(
          settings?.nextItemCount ?? ItemCountOption.initial(card.itemCount),
          card.itemCount,
        ),
        'nextItemSeconds': settings?.nextItemSeconds ?? ItemSecondsOption.initial,
      },
    });
    if (saved && mounted) setState(() => _lengthOpen = true);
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

  Future<void> _start() async {
    final s = ref.read(roomControllerProvider(widget.roomId)).state?.room.settings;
    if (s != null && s.nextModeId == aflamModeRef) {
      await _startAflam(s);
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
            child: Padding(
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
/// Change button. A party's host taps that line to set the game's length and
/// timer right there ([lengthOpen]); everyone else only reads it.
class _PickedQuiz extends ConsumerWidget {
  const _PickedQuiz({
    required this.settings,
    required this.isHost,
    required this.onPickQuiz,
    required this.onPatch,
    required this.lengthOpen,
    required this.onOpenLength,
  });

  final RoomSettings settings;
  final bool isHost;
  final VoidCallback onPickQuiz;
  final ValueChanged<Map<String, dynamic>> onPatch;
  final bool lengthOpen;
  final VoidCallback onOpenLength;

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
    final party = mode?.isParty ?? modeRef == 'party';
    final setsLength = party && isHost && lengthOpen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuizCardTile(card: card, horizontal: true, onTap: isHost ? onPickQuiz : null),
        const SizedBox(height: LammaSpace.sm),
        // On a narrow phone the button goes under the line instead of squeezing it.
        Wrap(
          alignment: setsLength ? WrapAlignment.end : WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: LammaSpace.sm,
          runSpacing: LammaSpace.sm,
          children: [
            if (party && !isHost)
              GameSummary(settings: settings, quizItems: card.itemCount)
            else if (party && !lengthOpen)
              Squishy(
                onTap: onOpenLength,
                semanticLabel: l10n.gameLengthEdit,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: GameSummary(settings: settings, quizItems: card.itemCount),
                    ),
                    const SizedBox(width: LammaSpace.xs),
                    Icon(LammaIcons.chevronDown, size: LammaIconSize.md, color: c.textSecondary),
                  ],
                ),
              )
            else if (!party)
              // A party's timer is the host's own number; other modes play at a level.
              DifficultyBadge(
                choice: PlayDifficulty.tryParse(settings.nextDifficulty) ?? PlayDifficulty.medium,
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
        if (setsLength) ...[
          const SizedBox(height: LammaSpace.md),
          ItemCountOption(
            quizItems: card.itemCount,
            selected: settings.nextItemCount,
            onChanged: (n) => onPatch({'nextItemCount': ItemCountOption.within(n, card.itemCount)}),
          ),
          const SizedBox(height: LammaSpace.md),
          ItemSecondsOption(
            selected: settings.nextItemSeconds ?? ItemSecondsOption.initial,
            onChanged: (v) => onPatch({'nextItemSeconds': v}),
          ),
          if (detail!.asksWords) ...[
            const SizedBox(height: LammaSpace.md),
            AnswerWayOption(
              selected: settings.answerWay,
              onChanged: (w) => onPatch({'nextAnswerWay': w.name}),
            ),
          ],
        ],
      ],
    );
  }
}

/// Under the players: how the game is played. The host picks the mode (and a
/// level, for modes that have one); everyone reads a party's rules.
class _GameOptions extends ConsumerWidget {
  const _GameOptions({
    required this.settings,
    required this.isHost,
    required this.onPickMode,
    required this.onPatch,
  });

  final RoomSettings settings;
  final bool isHost;
  final ValueChanged<Mode> onPickMode;
  final ValueChanged<Map<String, dynamic>> onPatch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final quizId = settings.nextQuizId;
    final detail = quizId == null ? null : ref.watch(quizDetailProvider(quizId)).value;
    final card = detail?.card;
    if (card == null) return const SizedBox.shrink();
    final modeRef = settings.nextModeId;
    final mode = modeRef == null ? null : ref.watch(modeByRefProvider(modeRef)).value;
    final party = mode?.isParty ?? modeRef == 'party';
    final level = PlayDifficulty.tryParse(settings.nextDifficulty) ?? PlayDifficulty.medium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: LammaSpace.lg),
        if (isHost) _ModePicker(format: card.format.wire, selected: modeRef, onSelect: onPickMode),
        if (mode != null && !party) ...[
          if (isHost) const SizedBox(height: LammaSpace.sm),
          ModeExplainer(
            mode: mode,
            live: true,
            rules: level.level == null ? null : applyDifficulty(mode.parsed, level.level!),
          ),
        ],
        if (isHost && !party) ...[
          const SizedBox(height: LammaSpace.sm),
          DifficultyPicker(
            value: level,
            onChanged: (d) => onPatch({'nextDifficulty': d.wire}),

            showHeader: false,
          ),
        ],
        // A party's is with its count and seconds; a Bingo card is only ever tapped.
        if (!party && detail!.asksWords && !(mode?.parsed.bingo.enabled ?? false)) ...[
          if (isHost) ...[
            const SizedBox(height: LammaSpace.md),
            AnswerWayOption(
              selected: settings.answerWay,
              onChanged: (w) => onPatch({'nextAnswerWay': w.name}),
            ),
          ] else if (settings.answerWay == AnswerWay.typing) ...[
            const SizedBox(height: LammaSpace.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: GameChip(icon: LammaIcons.keyboard, label: context.l10n.answerWayTyped),
            ),
          ],
        ],
        if (party) ...[
          const SizedBox(height: LammaSpace.md),
          GlowCard(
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
        ],
      ],
    );
  }
}

class _StartButton extends ConsumerWidget {
  const _StartButton({
    required this.settings,
    required this.others,
    required this.starting,
    required this.onStart,
  });

  final RoomSettings settings;
  final int others;
  final bool starting;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final modeRef = settings.nextModeId;
    final picked = settings.nextQuizId != null && modeRef != null;
    final party =
        modeRef != null &&
        (ref.watch(modeByRefProvider(modeRef)).value?.isParty ?? modeRef == 'party');
    // A party is played against someone, whoever hosts it.
    final enough = !party || others > 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LammaButton(
          label: party ? l10n.startParty : l10n.play,
          icon: const Icon(LammaIcons.play),
          loading: starting,
          onPressed: picked && enough && !starting ? onStart : null,
        ),
        if (picked && !enough) ...[
          const SizedBox(height: LammaSpace.xs),
          Text(
            l10n.needOnePlayer,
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
                  child: UserAvatar(name: player.name, imageUrl: player.avatarUrl, size: 40),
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
                  child: UserAvatar(name: player.name, imageUrl: player.avatarUrl, size: 56),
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

/// A mode chip is a title and two lines of rules, so its rail grows with the
/// reader's text size.
double _modeRailHeight(BuildContext context) => MediaQuery.textScalerOf(context).scale(72) + 20;

class _ModePicker extends ConsumerWidget {
  const _ModePicker({required this.format, required this.selected, required this.onSelect});

  final String format;
  final String? selected;
  final ValueChanged<Mode> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modes = [...?ref.watch(modesProvider(format: format)).value]
      ..sort((a, b) => (b.isParty ? 1 : 0) - (a.isParty ? 1 : 0));
    return SizedBox(
      height: _modeRailHeight(context),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: modes.length,
        separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.sm),
        itemBuilder: (context, i) {
          final mode = modes[i];
          return ModeChip(
            mode: mode,
            selected: selected == mode.ref || selected == mode.id,
            onTap: () => onSelect(mode),
          );
        },
      ),
    );
  }
}
