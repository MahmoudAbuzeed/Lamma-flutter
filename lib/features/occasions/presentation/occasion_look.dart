import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/decor_art.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../rooms/data/room_controller.dart';
import '../domain/occasion.dart';

/// How each day is named and pictured.
extension OccasionLook on OccasionKind {
  String get emoji => switch (this) {
    OccasionKind.birthday => '🎂',
    OccasionKind.wedding => '💍',
    OccasionKind.graduation => '🎓',
    OccasionKind.farewell => '✈️',
    OccasionKind.gathering => '🎉',
  };

  String label(L10n l10n) => switch (this) {
    OccasionKind.birthday => l10n.occasionBirthday,
    OccasionKind.wedding => l10n.occasionWedding,
    OccasionKind.graduation => l10n.occasionGraduation,
    OccasionKind.farewell => l10n.occasionFarewell,
    OccasionKind.gathering => l10n.occasionGathering,
  };

  /// «عيد ميلاد سارة».
  String line(L10n l10n, String name) => switch (this) {
    OccasionKind.birthday => l10n.occasionBirthdayOf(name),
    OccasionKind.wedding => l10n.occasionWeddingOf(name),
    OccasionKind.graduation => l10n.occasionGraduationOf(name),
    OccasionKind.farewell => l10n.occasionFarewellOf(name),
    OccasionKind.gathering => l10n.occasionGatheringOf(name),
  };
}

/// Whose day it is: bunting, the picture of who it is about, and the day in words.
class OccasionBanner extends StatelessWidget {
  const OccasionBanner({required this.occasion, super.key, this.photo});

  final Occasion occasion;

  /// A picture just chosen, shown before it is saved.
  final ImageProvider? photo;

  static const double _face = 64;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final kind = occasion.occasion;
    final name = occasion.name.trim();
    final pictured = photo != null || (occasion.photoUrl ?? '').isNotEmpty;
    return GlowCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          const SizedBox(
            height: 30,
            width: double.infinity,
            child: ExcludeSemantics(child: CustomPaint(painter: BuntingPainter())),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              LammaSpace.lg,
              LammaSpace.xs,
              LammaSpace.lg,
              LammaSpace.lg,
            ),
            child: Row(
              children: [
                if (pictured)
                  UserAvatar(name: name, imageUrl: occasion.photoUrl, image: photo, size: _face)
                else
                  LammaEmoji(kind.emoji, size: _face - 8),
                const SizedBox(width: LammaSpace.lg),
                Expanded(
                  child: Text(
                    name.isEmpty ? kind.label(l10n) : kind.line(l10n, name),
                    style: LammaType.displaySm.copyWith(color: c.textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (pictured) ...[
                  const SizedBox(width: LammaSpace.sm),
                  LammaEmoji(kind.emoji, size: 36),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The banner of the room's occasion with the gap after it; nothing in any other room.
class RoomOccasionBanner extends ConsumerWidget {
  const RoomOccasionBanner({required this.roomId, super.key});

  final String? roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = roomId;
    if (room == null) return const SizedBox.shrink();
    final occasion = ref.watch(roomControllerProvider(room).select((r) => r.state?.occasion));
    if (occasion == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.lg),
      child: OccasionBanner(occasion: occasion),
    );
  }
}

/// A string of little flags hung across the top.
class BuntingPainter extends CustomPainter {
  const BuntingPainter();

  static const double _flag = 20;

  @override
  void paint(Canvas canvas, Size size) {
    double rope(double x) => 3 + 9 * math.sin(math.pi * (x / (size.width / 2) % 1));
    final line = Path()..moveTo(0, rope(0));
    for (var x = 0.0; x <= size.width; x += 4) {
      line.lineTo(x, rope(x));
    }
    final count = (size.width / (_flag * 1.25)).floor();
    final step = size.width / count;
    for (var i = 0; i < count; i++) {
      final x = step * (i + 0.5);
      final l = x - _flag * 0.42;
      final r = x + _flag * 0.42;
      canvas.drawPath(
        Path()
          ..moveTo(l, rope(l))
          ..lineTo(r, rope(r))
          ..lineTo(x, rope(x) + _flag * 0.86)
          ..close(),
        Paint()..color = DecorArt.balloons[i % DecorArt.balloons.length],
      );
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = DecorArt.goldDeep
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(BuntingPainter old) => false;
}
