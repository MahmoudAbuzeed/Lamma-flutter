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
      })
      // Loads the plan ahead of the settings sheet, which reads it once on opening.
      ..listen(entitlementsProvider, (_, _) {});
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
                icon: const Icon(LammaIcons.tune),
              ),
              PopupMenuButton<String>(
                onSelected: (v) => v == 'close' ? _confirmClose() : _muteAll(),
                itemBuilder: (_) => [
                  if (!callOff)
                    PopupMenuItem(
                      value: 'mute',
                      child: ListTile(
                        leading: const Icon(LammaIcons.micOff),
                        title: Text(l10n.muteAll),
                      ),
                    ),
                  PopupMenuItem(
                    value: 'close',
                    child: ListTile(
                      leading: Icon(LammaIcons.close, color: c.wrong),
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
                  GlowCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(LammaIcons.users, size: LammaIconSize.sm, color: c.textSecondary),
                            const SizedBox(width: LammaSpace.xs),
                            Text(
                              room.settings.maxPlayers == null
                                  ? '${state.players.length}'
                                  : '${state.players.length} / ${room.settings.maxPlayers}',
                              style: LammaType.statMd.copyWith(color: c.textSecondary),
                              textDirection: TextDirection.ltr,
                            ),
                            if (state.spectators.isNotEmpty) ...[
                              const SizedBox(width: LammaSpace.md),
                              Icon(LammaIcons.eye, size: LammaIconSize.sm, color: c.textMuted),
                              const SizedBox(width: LammaSpace.xs),
                              Text(
                                '${state.spectators.length}',
                                style: LammaType.statMd.copyWith(color: c.textMuted),
                                textDirection: TextDirection.ltr,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: LammaSpace.md),
                        Wrap(
                          spacing: LammaSpace.sm,
                          runSpacing: LammaSpace.md,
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
                      ],
                    ),
                  ),
                  const SizedBox(height: LammaSpace.lg),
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
                          const SizedBox(height: LammaSpace.sm),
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
                  UserAvatar(name: p.name, imageUrl: p.avatarUrl, size: 40),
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
                    icon: p.isSpectator ? LammaIcons.gamepad : LammaIcons.eye,
                    title: p.isSpectator ? l10n.makePlayer : l10n.makeSpectator,
                    onTap: () => run(
                      ctx,
                      () => _room.promote(p.userId, p.isSpectator ? 'PLAYER' : 'SPECTATOR'),
                    ),
                  ),
                  if (!callOff && inCall) ...[
                    LammaListRow(
                      icon: LammaIcons.micOff,
                      title: l10n.muteMic,
                      onTap: () =>
                          run(ctx, () => repo.livekitMute(widget.roomId, userId: p.userId)),
                    ),
                    LammaListRow(
                      icon: LammaIcons.phoneOff,
                      title: l10n.removeFromCall,
                      onTap: () => run(ctx, () => repo.livekitKick(widget.roomId, p.userId)),
                    ),
                  ],
                  LammaListRow(
                    icon: LammaIcons.userRemove,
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
    // The plan caps the room size; a bigger value answers ROOM_SIZE_PLAN. While
    // the plan is unknown, a room that already has no limit keeps offering it.
    final plan = ref.read(entitlementsProvider).value;
    final planMax = plan != null ? plan.maxPlayers : (s.maxPlayers == null ? null : maxRoomSeats);
    s = s.copyWith(maxPlayers: roomSizeWithin(s.maxPlayers, planMax));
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
                      RoomSizeRow(size: s.maxPlayers, planMax: planMax),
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
    final pane = LammaPanes.of(_hue);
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
            padding: const EdgeInsets.all(LammaSpace.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(LammaIcons.gavel, size: LammaIconSize.md, color: c.saffronText),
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
        separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.sm),
        itemBuilder: (context, i) => ModeChip(
          mode: modes[i],
          selected: selected == modes[i].ref || selected == modes[i].id,
          onTap: () => onSelect(modes[i]),
        ),
      ),
    );
  }
}
