import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/room_models.dart';

/// The "Players" row of a party's settings: the chosen size, or "no limit".
///
/// [planMax] is the largest room the host's plan allows, null when the plan has
/// no limit. A [RoomSizeSlider] goes in the next row of the same [RowGroup].
class RoomSizeRow extends StatelessWidget {
  const RoomSizeRow({required this.size, required this.planMax, super.key});

  /// Player seats; null is a room with no limit.
  final int? size;
  final int? planMax;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final size = roomSizeWithin(this.size, planMax);
    final cap = planMax;
    return LammaListRow(
      icon: LammaIcons.users,
      title: l10n.maxPlayers,
      subtitle: cap != null && cap < maxRoomSeats ? l10n.roomSizeCap(cap) : null,
      trailing: size == null
          ? Text(l10n.roomSizeUnlimited, style: LammaType.titleMd.copyWith(color: c.textPrimary))
          : Text(
              '$size',
              style: LammaType.statMd.copyWith(color: c.textPrimary),
              textDirection: TextDirection.ltr,
            ),
    );
  }
}

/// Picks a room size: 2 up to the plan's limit, and one more stop for a room
/// with no limit when the plan has none.
class RoomSizeSlider extends StatelessWidget {
  const RoomSizeSlider({
    required this.size,
    required this.planMax,
    required this.onChanged,
    super.key,
  });

  final int? size;
  final int? planMax;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final size = roomSizeWithin(this.size, planMax);
    final top = (planMax ?? maxRoomSeats).clamp(2, maxRoomSeats);
    final stops = planMax == null ? top + 1 : top;
    return Slider(
      value: (size ?? stops).toDouble(),
      min: 2,
      max: stops.toDouble(),
      divisions: stops > 2 ? stops - 2 : null,
      label: size == null ? context.l10n.roomSizeUnlimited : '$size',
      onChanged: stops > 2 ? (v) => onChanged(v.round() > top ? null : v.round()) : null,
    );
  }
}
