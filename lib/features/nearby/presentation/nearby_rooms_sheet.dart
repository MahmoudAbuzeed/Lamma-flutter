import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/nearby_access.dart';
import '../data/nearby_radio.dart';
import '../data/nearby_rooms.dart';
import '../domain/nearby_room.dart';

/// The way to the rooms around the player, under the code field on the party side. The phone must
/// be able to look for them: callers show it while [nearbyRoomsAvailableProvider].
class NearbyRoomsEntry extends ConsumerWidget {
  const NearbyRoomsEntry({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final found = ref.watch(nearbyRoomsProvider.select((rooms) => rooms.length));
    return GlowCard(
      padding: EdgeInsets.zero,
      child: LammaListRow(
        icon: LammaIcons.bluetooth,
        title: l10n.nearbyRooms,
        subtitle: found == 0 ? l10n.nearbyRoomsHint : l10n.nearbyRoomsFound(found),
        badge: found,
        onTap: () => unawaited(showNearbyRooms(context)),
      ),
    );
  }
}

/// Opens the list, and goes into the room picked there the way a typed code does.
Future<void> showNearbyRooms(BuildContext context) async {
  // Held first: the card that opened the list can be gone by the time a room is picked.
  final router = GoRouter.of(context);
  final code = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => const NearbyRoomsSheet(),
  );
  if (code != null) unawaited(router.push(Routes.roomByCode(code)));
}

/// What a nearby room is called: its own name, or its host's.
String nearbyRoomName(L10n l10n, NearbyRoom room) =>
    room.title ??
    (room.hostName == null
        ? l10n.inviteCodeLine(room.code)
        : l10n.pinnedRoomDefaultName(room.hostName!));

/// Every room around, those the player closed the card on too. Before the phone has said yes this
/// is where looking is explained and asked for; whatever stands in the way is said here, and the
/// code field stays as good a way in.
class NearbyRoomsSheet extends ConsumerWidget {
  const NearbyRoomsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final access =
        ref.watch(nearbyPermissionProvider(NearbyUse.find)).value ?? NearbyAccess.unsupported;
    final wanted = ref.watch(nearbyWantedProvider(NearbyUse.find));
    final ready = access == NearbyAccess.ready;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            0,
            LammaSpace.gutter,
            LammaSpace.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.nearbyRooms,
                style: LammaType.displayMd.copyWith(color: c.textPrimary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: LammaSpace.md),
              if (ready && wanted) const _Found() else _InTheWay(access: access),
              if (ready) ...[
                const SizedBox(height: LammaSpace.md),
                GlowCard(
                  padding: EdgeInsets.zero,
                  child: LammaSwitchRow(
                    icon: LammaIcons.bluetooth,
                    title: l10n.nearbyFindSwitch,
                    value: wanted,
                    onChanged: (on) => unawaited(
                      ref.read(nearbyWantedProvider(NearbyUse.find).notifier).set(on: on),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Found extends ConsumerWidget {
  const _Found();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final rooms = ref.watch(nearbyRoomsProvider);
    if (rooms.isEmpty) {
      return _Words(
        mood: MascotMood.thinking,
        title: l10n.nearbySearching,
        body: l10n.nearbySearchingHint,
      );
    }
    return Column(
      children: [
        for (final room in rooms)
          Padding(
            key: ValueKey('nearby-${room.id}'),
            padding: const EdgeInsets.only(bottom: LammaSpace.sm),
            child: _NearbyTile(room: room),
          ),
      ],
    );
  }
}

class _NearbyTile extends StatelessWidget {
  const _NearbyTile({required this.room});

  final NearbyRoom room;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.md),
      child: Row(
        children: [
          const LammaEmoji('🎉', size: 32),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nearbyRoomName(l10n, room),
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                // The code tells two rooms of the same name apart: it is on the host's screen.
                Row(
                  children: [
                    Text(
                      room.code,
                      style: LammaType.statSm.copyWith(color: c.textSecondary),
                      textDirection: TextDirection.ltr,
                    ),
                    const SizedBox(width: LammaSpace.md),
                    Flexible(
                      child: Text(
                        l10n.roomPlayersNow(room.players),
                        style: LammaType.labelMd.copyWith(color: c.textSecondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: LammaSpace.sm),
          LammaButton(
            label: l10n.join,
            size: LammaButtonSize.md,
            expand: false,
            onPressed: () => Navigator.pop(context, room.code),
          ),
        ],
      ),
    );
  }
}

/// Why nothing is being looked for, and the button that changes it where the app has one.
class _InTheWay extends ConsumerWidget {
  const _InTheWay({required this.access});

  final NearbyAccess access;

  Future<void> _clear(WidgetRef ref) async {
    final permission = ref.read(nearbyPermissionProvider(NearbyUse.find).notifier);
    final radio = ref.read(nearbyRadioProvider);
    await ref.read(nearbyWantedProvider(NearbyUse.find).notifier).set(on: true);
    await (access.canAsk ? permission.request() : radio.openSettings(access));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final (body, button) = switch (access) {
      NearbyAccess.ask => (l10n.nearbyAskBody, l10n.nearbyAskYes),
      NearbyAccess.askLocation => (l10n.nearbyAskLocationBody, l10n.nearbyAskYes),
      NearbyAccess.blocked => (l10n.nearbyFindBlocked, l10n.openPhoneSettings),
      // An iPhone lets no app open the Bluetooth switch, so there the words are all there is.
      NearbyAccess.off => (
        l10n.nearbyFindBluetoothOff,
        Theme.of(context).platform == TargetPlatform.android ? l10n.nearbyTurnOnBluetooth : null,
      ),
      NearbyAccess.locationOff => (l10n.nearbyFindLocationOff, l10n.openPhoneSettings),
      // The player switched looking off, on the row below.
      NearbyAccess.ready || NearbyAccess.unsupported => (l10n.nearbyAskBody, null),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Words(mood: MascotMood.happy, body: body),
        if (button != null) ...[
          const SizedBox(height: LammaSpace.lg),
          LammaButton(
            label: button,
            icon: const Icon(LammaIcons.bluetooth),
            onPressed: () => unawaited(_clear(ref)),
          ),
        ],
      ],
    );
  }
}

class _Words extends StatelessWidget {
  const _Words({required this.mood, required this.body, this.title});

  final MascotMood mood;
  final String? title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      children: [
        Mascot(size: 72, mood: mood),
        const SizedBox(height: LammaSpace.md),
        if (title != null)
          Text(
            title!,
            style: LammaType.titleMd.copyWith(color: c.textPrimary),
            textAlign: TextAlign.center,
          ),
        Text(
          body,
          style: LammaType.bodyLg.copyWith(color: c.textSecondary),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
