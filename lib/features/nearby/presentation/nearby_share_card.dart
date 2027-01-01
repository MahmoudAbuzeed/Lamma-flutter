import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/nearby_access.dart';
import '../data/nearby_radio.dart';
import '../data/nearby_share.dart';

/// Under the room code, on the phone that made the room: whether people nearby see it, and the
/// switch that stops it. Turning it on is also the moment the system asks about Bluetooth, with
/// what it is for written on the row.
class NearbyShareCard extends ConsumerWidget {
  const NearbyShareCard({required this.roomId, super.key});

  final String roomId;

  Future<void> _flip(WidgetRef ref, NearbyShareStatus status, {required bool on}) async {
    final permission = ref.read(nearbyPermissionProvider(NearbyUse.share).notifier);
    final radio = ref.read(nearbyRadioProvider);
    await ref.read(nearbyWantedProvider(NearbyUse.share).notifier).set(on: on);
    if (!on) return;
    if (status == NearbyShareStatus.ask) await permission.request();
    if (status == NearbyShareStatus.blocked) await radio.openSettings(NearbyAccess.blocked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final status = ref.watch(nearbyShareProvider(roomId));
    if (status == NearbyShareStatus.hidden) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.md),
      child: GlowCard(
        padding: EdgeInsets.zero,
        child: LammaSwitchRow(
          icon: LammaIcons.bluetooth,
          title: l10n.nearbyShareTitle,
          subtitle: switch (status) {
            NearbyShareStatus.blocked => l10n.nearbyShareBlocked,
            NearbyShareStatus.bluetoothOff => l10n.nearbyShareBluetoothOff,
            NearbyShareStatus.waiting => l10n.nearbyShareWaiting,
            NearbyShareStatus.on => l10n.nearbyShareOn,
            NearbyShareStatus.failed => l10n.nearbyShareFailed,
            _ => l10n.nearbyShareBody,
          },
          // What the phone is about to ask for, or what the player has to do, in full.
          subtitleLines: 4,
          value: status.switchedOn,
          onChanged: (on) => unawaited(_flip(ref, status, on: on)),
        ),
      ),
    );
  }
}
