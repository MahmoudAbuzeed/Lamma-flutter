import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/room_controller.dart';
import '../data/rooms_repository.dart';
import '../domain/room_models.dart';
import 'waiting_strip.dart';

/// The longest name the server takes for a room.
const int roomNameMax = 80;

/// The name a pinned room gets when its owner gave it none.
String defaultRoomName(BuildContext context, WidgetRef ref) =>
    context.l10n.pinnedRoomDefaultName(ref.read(authControllerProvider).user?.name.trim() ?? '');

/// Asks for a room's name; null when the player backed out.
Future<String?> showRoomNameSheet(
  BuildContext context, {
  required String title,
  required String action,
  String? note,
  String initial = '',
  String? label,
  int maxLength = roomNameMax,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _RoomNameSheet(
    title: title,
    action: action,
    note: note,
    initial: initial,
    label: label,
    maxLength: maxLength,
  ),
);

class _RoomNameSheet extends StatefulWidget {
  const _RoomNameSheet({
    required this.title,
    required this.action,
    required this.initial,
    required this.maxLength,
    this.note,
    this.label,
  });

  final String title;
  final String action;
  final String? note;
  final String initial;
  final int maxLength;

  /// What is named, when it is not the room.
  final String? label;

  @override
  State<_RoomNameSheet> createState() => _RoomNameSheetState();
}

class _RoomNameSheetState extends State<_RoomNameSheet> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          LammaSpace.gutter,
          LammaSpace.gutter,
          LammaSpace.gutter,
          LammaSpace.gutter + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
            if (widget.note != null) ...[
              const SizedBox(height: LammaSpace.xs),
              Text(widget.note!, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
            ],
            const SizedBox(height: LammaSpace.lg),
            LammaTextField(
              label: widget.label ?? context.l10n.roomTitle,
              hint: widget.label == null ? context.l10n.roomTitleHint : null,
              controller: _name,
              autofocus: true,
              maxLength: widget.maxLength,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: LammaSpace.lg),
            ListenableBuilder(
              listenable: _name,
              builder: (_, _) => LammaButton(
                label: widget.action,
                onPressed: _name.text.trim().isEmpty ? null : _submit,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pins a room that was just made. The room stands either way: a refusal (three rooms are
/// pinned already) is only said.
Future<void> pinNewRoom(
  BuildContext context,
  WidgetRef ref, {
  required String roomId,
  required String name,
}) async {
  try {
    await ref
        .read(roomsRepositoryProvider)
        .pin(roomId, title: name.isEmpty ? defaultRoomName(context, ref) : name);
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

/// The room's name and whether it stays, chosen before the room is made.
class RoomNameAndPin extends StatelessWidget {
  const RoomNameAndPin({
    required this.name,
    required this.pinned,
    required this.onPinned,
    super.key,
  });

  final TextEditingController name;
  final bool pinned;
  final ValueChanged<bool> onPinned;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LammaTextField(
          label: l10n.roomTitle,
          hint: l10n.roomTitleHint,
          controller: name,
          maxLength: roomNameMax,
          textInputAction: TextInputAction.done,
        ),
        const SizedBox(height: LammaSpace.md),
        RowGroup(
          children: [
            LammaSwitchRow(
              key: const ValueKey('pin-new-room'),
              icon: LammaIcons.pin,
              title: l10n.pinRoom,
              subtitle: l10n.pinRoomHint,
              value: pinned,
              onChanged: onPinned,
            ),
          ],
        ),
      ],
    );
  }
}

/// The lobby's word on keeping the room: its host can pin it, and in a pinned one anybody can
/// call the players who are not there. Shows nothing to a guest of a room that is not pinned.
class PinnedRoomCard extends ConsumerStatefulWidget {
  const PinnedRoomCard({required this.roomId, super.key});

  final String roomId;

  @override
  ConsumerState<PinnedRoomCard> createState() => _PinnedRoomCardState();
}

class _PinnedRoomCardState extends ConsumerState<PinnedRoomCard> {
  bool _busy = false;

  /// Counts the wait between two calls down, a minute at a time.
  Timer? _tick;

  RoomController get _room => ref.read(roomControllerProvider(widget.roomId).notifier);

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pin(Room room) async {
    final l10n = context.l10n;
    final given = room.title?.trim() ?? '';
    final name = await showRoomNameSheet(
      context,
      title: l10n.pinRoom,
      note: l10n.pinRoomHint,
      action: l10n.pinRoom,
      initial: given.isEmpty ? defaultRoomName(context, ref) : given,
    );
    if (name == null || !mounted) return;
    await _run(() async {
      await _room.pin(name);
      if (mounted) showToast(context, l10n.roomPinned);
    });
  }

  Future<void> _call() => _run(() async {
    final l10n = context.l10n;
    final call = await _room.callPlayers();
    if (!mounted) return;
    showToast(context, switch (call) {
      RoomCall(:final notified) when notified > 0 => l10n.calledPlayers(notified),
      RoomCall(away: 0) => l10n.nobodyToCall,
      _ => l10n.callReachedNobody,
    });
  });

  /// Minutes until the room can be called again; zero when it can be now.
  int _minutesLeft(DateTime? again) {
    final left = again?.difference(DateTime.now()) ?? Duration.zero;
    _tick?.cancel();
    if (left <= Duration.zero) return 0;
    // Wakes when the number of minutes shown changes.
    final untilChange = Duration(milliseconds: (left.inMilliseconds - 1) % 60000 + 1);
    _tick = Timer(untilChange, () {
      if (mounted) setState(() {});
    });
    return (left.inMilliseconds / 60000).ceil();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (state, again) = ref.watch(
      roomControllerProvider(widget.roomId).select((s) => (s.state, s.callAgainAt)),
    );
    final myId = ref.watch(authControllerProvider.select((s) => s.user?.id));
    if (state == null) return const SizedBox.shrink();
    final room = state.room;
    if (!room.isPinned) {
      if (!state.iAmHost) return const SizedBox.shrink();
      return RowGroup(
        children: [
          LammaListRow(
            key: const ValueKey('pin-room'),
            icon: LammaIcons.pin,
            title: l10n.pinRoom,
            subtitle: l10n.pinRoomHint,
            onTap: _busy ? null : () => _pin(room),
          ),
        ],
      );
    }
    final owner = state.player(room.ownerUserId!)?.name;
    final wait = _minutesLeft(again);
    final c = context.colors;
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LammaIcons.pin, size: LammaIconSize.md, color: c.saffronText),
              const SizedBox(width: LammaSpace.sm),
              Flexible(
                child: Text(
                  l10n.pinnedRoom,
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                ),
              ),
              if (owner != null && room.ownerUserId != myId)
                Expanded(
                  child: Text(
                    l10n.pinnedRoomOwner(owner),
                    textAlign: TextAlign.end,
                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
          const SizedBox(height: LammaSpace.xs),
          Text(l10n.callPlayersHint, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
          const SizedBox(height: LammaSpace.md),
          LammaButton(
            key: const ValueKey('call-players'),
            label: wait > 0 ? l10n.callAgainIn(wait) : l10n.callPlayers,
            icon: const Icon(LammaIcons.callOut),
            kind: LammaButtonKind.secondary,
            size: LammaButtonSize.md,
            loading: _busy,
            onPressed: _busy || wait > 0 ? null : _call,
          ),
        ],
      ),
    );
  }
}

/// Asks before a pinned room goes: from everyone's home when [mine], else from this player's.
Future<bool> confirmDropRoom(BuildContext context, {required bool mine}) async {
  final l10n = context.l10n;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(mine ? l10n.unpinRoomConfirm : l10n.forgetRoomConfirm),
      content: Text(mine ? l10n.unpinRoomNote : l10n.forgetRoomNote),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(mine ? l10n.unpinRoom : l10n.forgetRoom),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// The player's pinned rooms on Party Home, in use or empty: the first [folded], and the rest
/// on a tap.
class PinnedRoomsSection extends StatefulWidget {
  const PinnedRoomsSection({required this.rooms, super.key});

  final List<RoomSummary> rooms;

  static const int folded = 3;

  @override
  State<PinnedRoomsSection> createState() => _PinnedRoomsSectionState();
}

class _PinnedRoomsSectionState extends State<PinnedRoomsSection> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final rooms = widget.rooms;
    final folds = rooms.length > PinnedRoomsSection.folded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: context.l10n.pinnedRooms,
          onSeeAll: folds && !_all ? () => setState(() => _all = true) : null,
        ),
        const SizedBox(height: LammaSpace.sm),
        for (final r in _all ? rooms : rooms.take(PinnedRoomsSection.folded))
          Padding(
            key: ValueKey('pinned-${r.id}'),
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
            child: RoomTile(room: r),
          ),
      ],
    );
  }
}
