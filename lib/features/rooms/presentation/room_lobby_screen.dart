import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../call/presentation/call_widgets.dart';
import '../../discover/data/discover_repository.dart';
import '../../home/presentation/widgets/home_widgets.dart';
import '../../monetization/data/subscription_repository.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/domain/mode.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../quiz/presentation/quiz_detail_screen.dart';
import '../data/room_controller.dart';
import '../data/rooms_repository.dart';
import '../domain/room_models.dart';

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
      appBar: AppBar(backgroundColor: Colors.transparent),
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
  QuizCard? _quiz;
  Mode? _mode;
  bool _starting = false;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(roomControllerProvider(widget.roomId).notifier)
          .join(code: widget.code, inviteCode: widget.inviteCode);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final session = ref.watch(roomControllerProvider(widget.roomId));
    final myId = ref.watch(authControllerProvider.select((s) => s.user?.id));
    ref.listen(roomControllerProvider(widget.roomId).select((s) => s.matchId), (prev, next) {
      if (next != null && next != prev && mounted) {
        context.push('${Routes.match(next)}?room=${widget.roomId}');
      }
    });
    ref.listen(roomControllerProvider(widget.roomId).select((s) => s.status), (_, status) {
      if ((status == RoomStatus.kicked || status == RoomStatus.closed) && mounted && !_left) {
        _left = true;
        context.pop();
      }
    });
    final state = session.state;
    final room = state?.room;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _left) return;
        _left = true;
        await ref.read(roomControllerProvider(widget.roomId).notifier).leave();
        if (context.mounted) context.pop();
      },
      child: LammaScaffold(
        accent: c.coral,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text(room?.title ?? l10n.tabLive),
          actions: [
            if (session.iAmHost)
              IconButton(
                onPressed: () => _settingsSheet(context, room!),
                icon: const Icon(Icons.tune_rounded),
              ),
          ],
        ),
        body: session.status == RoomStatus.joining || state == null
            ? Center(
                child: session.status == RoomStatus.error
                    ? Text(
                        session.lastErrorCode ?? l10n.errorGeneric,
                        style: TextStyle(color: c.wrong),
                      )
                    : const Mascot(size: 120, mood: MascotMood.thinking),
              )
            : ListView(
                padding: const EdgeInsets.all(LammaSpace.gutter),
                children: [
                  StaggerIn(
                    index: 0,
                    child: GlowCard(
                      glow: GlowLevel.card,
                      accent: c.coral,
                      child: Column(
                        children: [
                          Text(
                            room!.code,
                            style: LammaType.displayXl.copyWith(
                              color: c.textPrimary,
                              letterSpacing: 4,
                            ),
                            textDirection: TextDirection.ltr,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: LammaButton(
                                  label: '📋',
                                  kind: LammaButtonKind.secondary,
                                  size: LammaButtonSize.md,
                                  onPressed: () {
                                    Clipboard.setData(ClipboardData(text: room.code));
                                    showToast(context, room.code);
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: LammaButton(
                                  label: '💬 WhatsApp',
                                  size: LammaButtonSize.md,
                                  onPressed: () => _share(whatsapp: true),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: LammaButton(
                                  label: '🔗',
                                  kind: LammaButtonKind.secondary,
                                  size: LammaButtonSize.md,
                                  onPressed: () => _share(),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  CallBar(roomId: widget.roomId),
                  VideoStrip(roomId: widget.roomId),
                  const SizedBox(height: 10),
                  Text(
                    '👥 ${state.players.length} / ${room.settings.maxPlayers}',
                    style: LammaType.titleMd.copyWith(color: c.textSecondary),
                    textDirection: TextDirection.ltr,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final (i, p) in state.players.indexed)
                        StaggerIn(
                          index: i,
                          child: _PlayerAvatar(
                            player: p,
                            isMe: p.userId == myId,
                            onLongPress: session.iAmHost && p.userId != myId
                                ? () => _playerSheet(context, p)
                                : null,
                          ),
                        ),
                    ],
                  ),
                  if (state.spectators.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      '👀 ${state.spectators.length}',
                      style: LammaType.labelLg.copyWith(color: c.textMuted),
                    ),
                  ],
                  const SizedBox(height: 20),
                  if (session.rematchAt != null)
                    GlowCard(
                      glow: GlowLevel.soft,
                      child: Row(
                        children: [
                          const Text('🔁', style: TextStyle(fontSize: 20)),
                          const SizedBox(width: 10),
                          Countdown(
                            until: session.rematchAt!.toUtc(),
                            style: LammaType.displaySm.copyWith(color: c.saffronText),
                          ),
                        ],
                      ),
                    ),
                  if (session.iAmHost) ...[
                    _quiz == null
                        ? LammaButton(
                            label: '🎯  ${l10n.search}',
                            kind: LammaButtonKind.secondary,
                            onPressed: _pickQuiz,
                          )
                        : QuizCardTile(card: _quiz!, horizontal: true, onTap: _pickQuiz),
                    if (_quiz != null) ...[
                      const SizedBox(height: 10),
                      _ModePicker(
                        format: _quiz!.format.wire,
                        selected: _mode,
                        onSelect: (m) => setState(() => _mode = m),
                      ),
                    ],
                    const SizedBox(height: 16),
                    LammaButton(
                      label: '▶️  ${l10n.play}',
                      loading: _starting,
                      onPressed: _quiz == null || _mode == null || _starting ? null : _start,
                    ),
                  ] else
                    Center(
                      child: Column(
                        children: [
                          const Mascot(size: 90, mood: MascotMood.idle),
                          const SizedBox(height: 6),
                          Text(
                            l10n.loading,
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

  Future<void> _share({bool whatsapp = false}) async {
    final invite =
        ref.read(roomControllerProvider(widget.roomId)).invite ??
        await ref.read(roomControllerProvider(widget.roomId).notifier).createInvite();
    if (invite == null) return;
    ref
        .read(analyticsProvider)
        .track(
          'invite_share',
          props: {'roomId': widget.roomId, 'channel': whatsapp ? 'whatsapp' : 'share'},
        );
    if (whatsapp && invite.whatsapp != null) {
      final uri = Uri.parse(invite.whatsapp!);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
    }
    await SharePlus.instance.share(ShareParams(text: invite.link));
  }

  Future<void> _pickQuiz() async {
    final card = await showModalBottomSheet<QuizCard>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _QuizPickerSheet(),
    );
    if (card != null) {
      setState(() {
        _quiz = card;
        _mode = null;
      });
    }
  }

  Future<void> _start() async {
    setState(() => _starting = true);
    final err = await ref
        .read(roomControllerProvider(widget.roomId).notifier)
        .start(quizId: _quiz!.id, modeRef: _mode!.ref);
    if (mounted) {
      setState(() => _starting = false);
      if (err != null) showToast(context, err.message.isEmpty ? err.code : err.message);
    }
  }

  void _playerSheet(BuildContext context, RoomPlayer p) {
    final n = ref.read(roomControllerProvider(widget.roomId).notifier);
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(p.name), leading: const Text('🙂')),
            ListTile(
              leading: const Text('👀'),
              title: Text(p.isSpectator ? 'PLAYER' : 'SPECTATOR'),
              onTap: () {
                n.promote(p.userId, p.isSpectator ? 'PLAYER' : 'SPECTATOR');
                Navigator.pop(ctx);
              },
            ),
            ListTile(
              leading: const Text('🚪'),
              title: Text(ctx.l10n.cancel),
              onTap: () {
                n.kick(p.userId);
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _settingsSheet(BuildContext context, Room room) {
    final n = ref.read(roomControllerProvider(widget.roomId).notifier);
    var s = room.settings;
    // The plan caps the room size; a bigger value answers ROOM_SIZE_PLAN.
    final cap = (ref.read(entitlementsProvider).value?.maxPlayers ?? 12).clamp(2, 12);
    if (s.maxPlayers > cap) s = s.copyWith(maxPlayers: cap);
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Text('👥'),
                    Expanded(
                      child: Slider(
                        value: s.maxPlayers.toDouble(),
                        min: 2,
                        max: cap.toDouble(),
                        divisions: cap - 2,
                        label: '${s.maxPlayers}',
                        onChanged: (v) => setSheet(() => s = s.copyWith(maxPlayers: v.round())),
                      ),
                    ),
                    Text('${s.maxPlayers}'),
                  ],
                ),
                if (cap < 12)
                  Text(
                    ctx.l10n.roomSizeCap(cap),
                    style: LammaType.labelSm.copyWith(color: ctx.colors.textMuted),
                  ),
                SwitchListTile(
                  title: const Text('🎥'),
                  value: s.videoEnabled,
                  onChanged: (v) => setSheet(() => s = s.copyWith(videoEnabled: v)),
                ),
                SwitchListTile(
                  title: const Text('🚪 late join'),
                  value: s.allowLateJoin,
                  onChanged: (v) => setSheet(() => s = s.copyWith(allowLateJoin: v)),
                ),
                SwitchListTile(
                  title: const Text('🔁 auto rematch'),
                  value: s.autoRematch,
                  onChanged: (v) => setSheet(() => s = s.copyWith(autoRematch: v)),
                ),
                LammaButton(
                  label: ctx.l10n.save,
                  size: LammaButtonSize.md,
                  onPressed: () async {
                    final err = await n.updateSettings(s.toJson());
                    if (ctx.mounted) {
                      if (err != null) showToast(ctx, err.message);
                      Navigator.pop(ctx);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerAvatar extends StatelessWidget {
  const _PlayerAvatar({required this.player, required this.isMe, this.onLongPress});

  final RoomPlayer player;
  final bool isMe;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Squishy(
      onLongPress: onLongPress,
      child: SizedBox(
        width: 76,
        child: Column(
          children: [
            Stack(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: isMe ? c.saffron.withValues(alpha: 0.3) : c.surfaceRaised,
                  child: Text(
                    player.name.isEmpty ? '?' : player.name.characters.first,
                    style: LammaType.displaySm.copyWith(color: c.textPrimary),
                  ),
                ),
                if (player.isHost)
                  const Positioned(
                    top: -2,
                    right: -2,
                    child: Text('👑', style: TextStyle(fontSize: 16)),
                  ),
                Positioned(
                  bottom: 0,
                  right: 4,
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
  final Mode? selected;
  final ValueChanged<Mode> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modes = ref.watch(modesProvider(format: format)).value ?? const <Mode>[];
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: modes.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) => ModeChip(
          mode: modes[i],
          selected: selected?.id == modes[i].id,
          onTap: () => onSelect(modes[i]),
        ),
      ),
    );
  }
}

class _QuizPickerSheet extends ConsumerStatefulWidget {
  const _QuizPickerSheet();

  @override
  ConsumerState<_QuizPickerSheet> createState() => _QuizPickerSheetState();
}

class _QuizPickerSheetState extends ConsumerState<_QuizPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(discoverFeedProvider).value;
    final results = _query.length >= 2 ? ref.watch(searchQuizzesProvider(_query)).value : null;
    final cards = results ?? <QuizCard>{...?feed?.featured, ...?feed?.popular}.toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      builder: (context, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              autofocus: true,
              decoration: InputDecoration(
                hintText: context.l10n.searchHint,
                isDense: true,
                prefixIcon: const Icon(Icons.search_rounded),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: ListView.separated(
              controller: controller,
              padding: const EdgeInsets.all(16),
              itemCount: cards.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) => QuizCardTile(
                card: cards[i],
                horizontal: true,
                onTap: () => Navigator.pop(context, cards[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
