import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/socket/ack.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../call/data/call_controller.dart';
import '../../call/presentation/call_widgets.dart';
import '../../home/presentation/widgets/home_widgets.dart';
import '../../monetization/data/subscription_repository.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/domain/mode.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../quiz/presentation/quiz_detail_screen.dart';
import '../data/room_controller.dart';
import '../data/rooms_repository.dart';
import '../domain/room_models.dart';
import 'invite_friends_sheet.dart';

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
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Mascot(size: 110, mood: MascotMood.sad),
                  const SizedBox(height: 12),
                  Text(describeError(context, _error!), textAlign: TextAlign.center),
                ],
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
  bool _starting = false;
  bool _left = false;

  RoomController get _room => ref.read(roomControllerProvider(widget.roomId).notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _room.join(code: widget.code, inviteCode: widget.inviteCode);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final session = ref.watch(roomControllerProvider(widget.roomId));
    final myId = ref.watch(authControllerProvider.select((s) => s.user?.id));
    final callOff =
        ref.watch(callControllerProvider(widget.roomId).select((s) => s.status)) ==
        CallStatus.unavailable;
    ref
      ..listen(roomControllerProvider(widget.roomId).select((s) => s.matchId), (prev, next) {
        if (next != null && next != prev && mounted) {
          context.push('${Routes.match(next)}?room=${widget.roomId}');
        }
      })
      ..listen(roomControllerProvider(widget.roomId).select((s) => s.status), (_, status) {
        if ((status == RoomStatus.kicked || status == RoomStatus.closed) && mounted && !_left) {
          _left = true;
          context.pop();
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
      });
    final state = session.state;
    final room = state?.room;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _left) return;
        _left = true;
        await _room.leave();
        if (context.mounted) context.pop();
      },
      child: LammaScaffold(
        accent: c.coral,
        appBar: LammaAppBar(
          title: (room?.title?.isNotEmpty ?? false) ? room!.title : l10n.tabLive,
          actions: [
            if (session.iAmHost && room != null) ...[
              IconButton(
                tooltip: l10n.roomSettings,
                onPressed: () => _settingsSheet(context, room),
                icon: const Icon(Icons.tune_rounded),
              ),
              PopupMenuButton<String>(
                onSelected: (v) => v == 'close' ? _confirmClose() : _muteAll(),
                itemBuilder: (_) => [
                  if (!callOff)
                    PopupMenuItem(
                      value: 'mute',
                      child: ListTile(
                        leading: const Icon(Icons.mic_off_rounded),
                        title: Text(l10n.muteAll),
                      ),
                    ),
                  PopupMenuItem(
                    value: 'close',
                    child: ListTile(
                      leading: Icon(Icons.close_rounded, color: c.wrong),
                      title: Text(l10n.closeRoom),
                    ),
                  ),
                ],
              ),
            ],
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
                              icon: const Icon(Icons.refresh_rounded),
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
                  StaggerIn(
                    index: 0,
                    child: _CodeCard(
                      roomId: widget.roomId,
                      code: room.code,
                      isPublic: room.isPublic,
                    ),
                  ),
                  const SizedBox(height: LammaSpace.md),
                  CallBar(roomId: widget.roomId),
                  VideoStrip(roomId: widget.roomId),
                  const SizedBox(height: LammaSpace.md),
                  Row(
                    children: [
                      Icon(Icons.group_rounded, size: 18, color: c.textSecondary),
                      const SizedBox(width: LammaSpace.xs),
                      Text(
                        '${state.players.length} / ${room.settings.maxPlayers}',
                        style: LammaType.titleMd.copyWith(color: c.textSecondary),
                        textDirection: TextDirection.ltr,
                      ),
                      if (state.spectators.isNotEmpty) ...[
                        const SizedBox(width: LammaSpace.md),
                        Icon(Icons.visibility_rounded, size: 18, color: c.textMuted),
                        const SizedBox(width: LammaSpace.xs),
                        Text(
                          '${state.spectators.length}',
                          style: LammaType.labelLg.copyWith(color: c.textMuted),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: LammaSpace.sm),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final (i, p) in state.players.indexed)
                        StaggerIn(
                          index: i,
                          child: _PlayerAvatar(
                            roomId: widget.roomId,
                            player: p,
                            isMe: p.userId == myId,
                            onLongPress: session.iAmHost && p.userId != myId
                                ? () => _playerSheet(context, p, callOff: callOff)
                                : null,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: LammaSpace.xl),
                  if (session.rematchAt != null) ...[
                    GlowCard(
                      glow: GlowLevel.soft,
                      child: Row(
                        children: [
                          Icon(Icons.replay_rounded, color: c.saffronText),
                          const SizedBox(width: 10),
                          Countdown(
                            until: session.rematchAt!.toUtc(),
                            style: LammaType.displaySm.copyWith(color: c.saffronText),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: LammaSpace.md),
                  ],
                  _PickedQuiz(
                    settings: room.settings,
                    isHost: session.iAmHost,
                    onPickQuiz: _pickQuiz,
                    onPickMode: (m) => _room.updateSettings({'nextModeId': m.ref}),
                    onPickDifficulty: (d) => _room.updateSettings({'nextDifficulty': d.wire}),
                  ),
                  const SizedBox(height: LammaSpace.lg),
                  if (session.iAmHost)
                    _StartButton(
                      settings: room.settings,
                      others: state.players.where((p) => p.userId != myId).length,
                      starting: _starting,
                      onStart: _start,
                    )
                  else
                    Center(
                      child: Column(
                        children: [
                          const Mascot(size: 90, mood: MascotMood.idle),
                          const SizedBox(height: 6),
                          Text(
                            l10n.waitingForHost,
                            style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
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

  Future<void> _pickQuiz() async {
    final card = await context.push<QuizCard>(Routes.quizPicker);
    if (card == null || !mounted) return;
    final modes = await ref.read(modesProvider(format: card.format.wire).future);
    final mode = modes.where((m) => m.isParty).firstOrNull ?? modes.firstOrNull;
    final err = await _room.updateSettings({'nextQuizId': card.id, 'nextModeId': ?mode?.ref});
    if (err != null && mounted) showToast(context, err.message.isEmpty ? err.code : err.message);
  }

  Future<void> _start() async {
    final s = ref.read(roomControllerProvider(widget.roomId)).state?.room.settings;
    if (s?.nextQuizId == null || s?.nextModeId == null) return;
    setState(() => _starting = true);
    final err = await _room.start(
      quizId: s!.nextQuizId!,
      modeRef: s.nextModeId!,
      difficulty: s.nextDifficulty,
    );
    if (mounted) {
      setState(() => _starting = false);
      if (err != null) showToast(context, err.message.isEmpty ? err.code : err.message);
    }
    ref
        .read(analyticsProvider)
        .track(
          'party_start',
          props: {'roomId': widget.roomId, 'difficulty': s.nextDifficulty ?? 'MEDIUM'},
        );
  }

  Future<void> _confirmClose() async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.closeRoomConfirm),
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

  void _playerSheet(BuildContext context, RoomPlayer p, {required bool callOff}) {
    final l10n = context.l10n;
    final repo = ref.read(roomsRepositoryProvider);
    final inCall = ref.read(roomControllerProvider(widget.roomId)).media[p.userId]?.inCall ?? false;
    Future<void> run(BuildContext ctx, Future<void> Function() action) async {
      Navigator.pop(ctx);
      try {
        await action();
      } catch (e) {
        if (context.mounted) showError(context, e);
      }
    }

    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(LammaSpace.gutter),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  UserAvatar(name: p.name, size: 40),
                  const SizedBox(width: LammaSpace.md),
                  Expanded(
                    child: Text(
                      p.name,
                      style: LammaType.titleLg.copyWith(color: ctx.colors.textPrimary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: LammaSpace.md),
              RowGroup(
                children: [
                  LammaListRow(
                    icon: p.isSpectator ? Icons.sports_esports_rounded : Icons.visibility_rounded,
                    title: p.isSpectator ? l10n.makePlayer : l10n.makeSpectator,
                    onTap: () => run(
                      ctx,
                      () => _room.promote(p.userId, p.isSpectator ? 'PLAYER' : 'SPECTATOR'),
                    ),
                  ),
                  if (!callOff && inCall) ...[
                    LammaListRow(
                      icon: Icons.mic_off_rounded,
                      title: l10n.muteMic,
                      onTap: () =>
                          run(ctx, () => repo.livekitMute(widget.roomId, userId: p.userId)),
                    ),
                    LammaListRow(
                      icon: Icons.phone_disabled_rounded,
                      title: l10n.removeFromCall,
                      onTap: () => run(ctx, () => repo.livekitKick(widget.roomId, p.userId)),
                    ),
                  ],
                  LammaListRow(
                    icon: Icons.person_remove_rounded,
                    title: l10n.kick,
                    danger: true,
                    onTap: () => run(ctx, () => _room.kick(p.userId)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _settingsSheet(BuildContext context, Room room) {
    var s = room.settings;
    // The plan caps the room size; a bigger value answers ROOM_SIZE_PLAN.
    final cap = (ref.read(entitlementsProvider).value?.maxPlayers ?? 12).clamp(2, 12);
    if (s.maxPlayers > cap) s = s.copyWith(maxPlayers: cap);
    final videoFlag = ref.read(flagProvider(FlagKeys.videoRooms));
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
                      LammaListRow(
                        icon: Icons.group_rounded,
                        title: l10n.maxPlayers,
                        subtitle: cap < 12 ? l10n.roomSizeCap(cap) : null,
                        trailing: Text(
                          '${s.maxPlayers}',
                          style: LammaType.titleMd.copyWith(color: ctx.colors.textPrimary),
                        ),
                      ),
                      Slider(
                        value: s.maxPlayers.toDouble(),
                        min: 2,
                        max: cap.toDouble(),
                        divisions: cap - 2,
                        label: '${s.maxPlayers}',
                        onChanged: (v) => setSheet(() => s = s.copyWith(maxPlayers: v.round())),
                      ),
                      if (videoFlag)
                        room.isPublic
                            ? LammaListRow(
                                icon: Icons.videocam_off_rounded,
                                title: l10n.videoCalls,
                                subtitle: l10n.videoPublicHint,
                                trailing: const Switch(value: false, onChanged: null),
                              )
                            : LammaSwitchRow(
                                icon: Icons.videocam_rounded,
                                title: l10n.videoCalls,
                                value: s.videoEnabled,
                                onChanged: (v) => setSheet(() => s = s.copyWith(videoEnabled: v)),
                              ),
                      LammaSwitchRow(
                        icon: Icons.login_rounded,
                        title: l10n.lateJoin,
                        value: s.allowLateJoin,
                        onChanged: (v) => setSheet(() => s = s.copyWith(allowLateJoin: v)),
                      ),
                      LammaSwitchRow(
                        icon: Icons.replay_rounded,
                        title: l10n.autoRematch,
                        value: s.autoRematch,
                        onChanged: (v) => setSheet(() => s = s.copyWith(autoRematch: v)),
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
                        if (!room.isPublic) 'videoEnabled': s.videoEnabled,
                        'allowLateJoin': s.allowLateJoin,
                        'autoRematch': s.autoRematch,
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

/// The big room code with the ways to bring people in.
class _CodeCard extends ConsumerWidget {
  const _CodeCard({required this.roomId, required this.code, required this.isPublic});

  final String roomId;
  final String code;
  final bool isPublic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      glow: GlowLevel.card,
      accent: c.coral,
      child: Column(
        children: [
          Text(
            code,
            style: LammaType.displayXl.copyWith(color: c.textPrimary, letterSpacing: 4),
            textDirection: TextDirection.ltr,
          ),
          Text(
            isPublic ? l10n.roomPublic : l10n.roomPrivate,
            style: LammaType.labelMd.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: LammaSpace.sm),
          Row(
            children: [
              Expanded(
                child: LammaButton(
                  label: l10n.copyCode,
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  kind: LammaButtonKind.secondary,
                  size: LammaButtonSize.md,
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code));
                    showToast(context, l10n.codeCopied);
                  },
                ),
              ),
              const SizedBox(width: LammaSpace.sm),
              Expanded(
                child: LammaButton(
                  label: l10n.whatsapp,
                  icon: const Icon(Icons.chat_rounded, size: 18),
                  kind: LammaButtonKind.secondary,
                  size: LammaButtonSize.md,
                  onPressed: () => shareRoomInvite(ref, roomId, whatsapp: true),
                ),
              ),
              const SizedBox(width: LammaSpace.sm),
              IconButton.filledTonal(
                tooltip: l10n.shareLink,
                onPressed: () => shareRoomInvite(ref, roomId),
                icon: const Icon(Icons.share_rounded),
              ),
            ],
          ),
          const SizedBox(height: LammaSpace.sm),
          LammaButton(
            label: l10n.inviteFriends,
            icon: const Icon(Icons.person_add_alt_1_rounded),
            size: LammaButtonSize.md,
            onPressed: () => showInviteFriendsSheet(context, roomId: roomId),
          ),
        ],
      ),
    );
  }
}

/// The host's pick, as everyone sees it; the host can change quiz and mode.
class _PickedQuiz extends ConsumerWidget {
  const _PickedQuiz({
    required this.settings,
    required this.isHost,
    required this.onPickQuiz,
    required this.onPickMode,
    required this.onPickDifficulty,
  });

  final RoomSettings settings;
  final bool isHost;
  final VoidCallback onPickQuiz;
  final ValueChanged<Mode> onPickMode;
  final ValueChanged<PlayDifficulty> onPickDifficulty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final quizId = settings.nextQuizId;
    if (quizId == null) {
      return isHost
          ? LammaButton(
              label: l10n.pickQuiz,
              icon: const Icon(Icons.category_rounded),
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
    final card = ref.watch(quizDetailProvider(quizId)).value?.card;
    final modeRef = settings.nextModeId;
    final mode = modeRef == null ? null : ref.watch(modeByRefProvider(modeRef)).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (card == null)
          const Padding(
            padding: EdgeInsets.all(LammaSpace.lg),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          QuizCardTile(card: card, horizontal: true, onTap: isHost ? onPickQuiz : null),
        const SizedBox(height: LammaSpace.sm),
        if (isHost && card != null)
          _ModePicker(format: card.format.wire, selected: modeRef, onSelect: onPickMode)
        else if (mode != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox(height: 92, child: ModeChip(mode: mode, selected: true)),
          ),
        if (card != null) ...[
          const SizedBox(height: LammaSpace.sm),
          if (isHost)
            DifficultyPicker(
              value: PlayDifficulty.tryParse(settings.nextDifficulty) ?? PlayDifficulty.medium,
              onChanged: onPickDifficulty,
              compact: true,
              showHeader: false,
            )
          else
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: DifficultyBadge(
                choice: PlayDifficulty.tryParse(settings.nextDifficulty) ?? PlayDifficulty.medium,
              ),
            ),
        ],
        if (mode?.isParty ?? modeRef == 'party') ...[
          const SizedBox(height: LammaSpace.sm),
          GlowCard(
            glow: GlowLevel.soft,
            accent: c.saffron,
            padding: const EdgeInsets.all(LammaSpace.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.gavel_rounded, color: c.saffronText),
                const SizedBox(width: LammaSpace.sm),
                Expanded(
                  child: Text(
                    l10n.partyRulesHint,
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

class _StartButton extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final picked = settings.nextQuizId != null && settings.nextModeId != null;
    final party = settings.nextModeId == 'party';
    final enough = !party || others > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LammaButton(
          label: party ? l10n.startParty : l10n.play,
          icon: const Icon(Icons.play_arrow_rounded),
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

class _PlayerAvatar extends ConsumerWidget {
  const _PlayerAvatar({
    required this.roomId,
    required this.player,
    required this.isMe,
    this.onLongPress,
  });

  final String roomId;
  final RoomPlayer player;
  final bool isMe;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final media = ref.watch(roomControllerProvider(roomId).select((s) => s.media[player.userId]));
    return Squishy(
      onLongPress: onLongPress,
      child: SizedBox(
        width: 76,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                SpeakingRing(
                  roomId: roomId,
                  userId: player.userId,
                  child: CircleAvatar(
                    radius: 28,
                    backgroundColor: isMe ? c.saffron.withValues(alpha: 0.3) : c.surfaceRaised,
                    child: Text(
                      player.name.isEmpty ? '?' : player.name.characters.first,
                      style: LammaType.displaySm.copyWith(color: c.textPrimary),
                    ),
                  ),
                ),
                if (player.isHost)
                  PositionedDirectional(
                    top: -4,
                    end: -4,
                    child: Icon(Icons.gavel_rounded, size: 18, color: c.saffronText),
                  ),
                if (media?.inCall ?? false)
                  PositionedDirectional(
                    top: -4,
                    start: -4,
                    child: Icon(
                      media!.mic ? Icons.headset_mic_rounded : Icons.mic_off_rounded,
                      size: 16,
                      color: media.mic ? c.textSecondary : c.wrong,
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
                      border: Border.all(color: c.canvas, width: 2),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              player.name,
              style: LammaType.labelMd.copyWith(color: c.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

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
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: modes.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) => ModeChip(
          mode: modes[i],
          selected: selected == modes[i].ref || selected == modes[i].id,
          onTap: () => onSelect(modes[i]),
        ),
      ),
    );
  }
}
