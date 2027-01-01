import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/nearby_memory.dart';
import '../data/nearby_rooms.dart';
import '../domain/nearby_room.dart';
import 'nearby_rooms_sheet.dart';

/// «فيه روم جنبك، تدخل؟»: a card over the tabs when a room is found nearby.
///
/// It lives in the shell, so a game, a room or any other page is never interrupted: a page over
/// the shell pauses what is watched here, and the phone stops looking. Watch and never
/// `ref.listen`, which goes on under a page.
class NearbyPrompt extends ConsumerWidget {
  const NearbyPrompt({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rooms = ref.watch(nearbyOffersProvider);
    return AnimatedSwitcher(
      duration: context.motion.structure ? Motion.enter : Duration.zero,
      transitionBuilder: (child, shown) => FadeTransition(
        opacity: shown,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.3), end: Offset.zero).animate(shown),
          child: child,
        ),
      ),
      child: rooms.isEmpty ? const SizedBox.shrink() : _PromptCard(rooms: rooms),
    );
  }
}

class _PromptCard extends ConsumerStatefulWidget {
  const _PromptCard({required this.rooms});

  final List<NearbyRoom> rooms;

  @override
  ConsumerState<_PromptCard> createState() => _PromptCardState();
}

class _PromptCardState extends ConsumerState<_PromptCard> {
  @override
  void initState() {
    super.initState();
    ref.read(hapticsProvider).light();
  }

  void _dismiss() =>
      ref.read(settledRoomsProvider.notifier).add([for (final room in widget.rooms) room.id]);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final rooms = widget.rooms;
    final only = rooms.length == 1 ? rooms.single : null;
    return Semantics(
      container: true,
      liveRegion: true,
      child: GlowCard(
        glow: GlowLevel.card,
        color: c.surfaceRaised,
        padding: const EdgeInsetsDirectional.fromSTEB(
          LammaSpace.md,
          LammaSpace.sm,
          LammaSpace.xs,
          LammaSpace.sm,
        ),
        child: Row(
          children: [
            const LammaEmoji('🎉', size: 32),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    only == null ? l10n.nearbyPromptMany(rooms.length) : l10n.nearbyPromptOne,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (only != null)
                    Text(
                      nearbyRoomName(l10n, only),
                      style: LammaType.labelMd.copyWith(color: c.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            LammaButton(
              label: only == null ? l10n.nearbyPromptSee : l10n.join,
              size: LammaButtonSize.md,
              expand: false,
              onPressed: () => unawaited(
                only == null
                    ? showNearbyRooms(context)
                    : context.push(Routes.roomByCode(only.code)),
              ),
            ),
            IconButton(
              tooltip: l10n.dismiss,
              visualDensity: VisualDensity.compact,
              onPressed: _dismiss,
              icon: Icon(LammaIcons.close, size: LammaIconSize.md, color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
