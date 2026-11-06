import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/rooms_repository.dart';
import '../domain/room_models.dart';

/// Live tab: Showdown hero, create / join a room, my rooms, public lobby.
class LiveTab extends ConsumerStatefulWidget {
  const LiveTab({super.key});

  @override
  ConsumerState<LiveTab> createState() => _LiveTabState();
}

class _LiveTabState extends ConsumerState<LiveTab> {
  final _code = TextEditingController();
  bool _creating = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    setState(() => _creating = true);
    try {
      final state = await ref
          .read(roomsRepositoryProvider)
          .create(lang: ref.read(localeControllerProvider).wire);
      ref.invalidate(myRoomsProvider);
      if (mounted) unawaited(context.push(Routes.room(state.room.id)));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final showdownOn = ref.watch(flagProvider(FlagKeys.showdown));
    final roomsOn = ref.watch(flagProvider(FlagKeys.rooms));
    final publicOn = ref.watch(flagProvider(FlagKeys.publicRooms));
    final mine = ref.watch(myRoomsProvider);
    final public = ref.watch(publicRoomsProvider);
    return RefreshIndicator(
      color: c.saffron,
      backgroundColor: c.surface,
      onRefresh: () async {
        ref
          ..invalidate(myRoomsProvider)
          ..invalidate(publicRoomsProvider);
        await ref.read(myRoomsProvider.future);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 8, LammaSpace.gutter, 32),
        children: [
          SafeArea(
            bottom: false,
            child: Text(l10n.tabLive, style: LammaType.displayLg.copyWith(color: c.textPrimary)),
          ),
          const SizedBox(height: 12),
          if (showdownOn)
            StaggerIn(
              index: 0,
              child: GlowCard(
                glow: GlowLevel.hero,
                accent: c.coral,
                gradient: LinearGradient(colors: [c.coral.withValues(alpha: 0.35), c.surface]),
                onTap: () => context.push(Routes.showdown),
                child: Row(
                  children: [
                    const Text('⚔️', style: TextStyle(fontSize: 40)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Showdown',
                            style: LammaType.displaySm.copyWith(color: c.textPrimary),
                          ),
                          Text('1 v 1', style: LammaType.labelLg.copyWith(color: c.textSecondary)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: c.textMuted),
                  ],
                ),
              ),
            ),
          if (roomsOn) ...[
            const SizedBox(height: 16),
            StaggerIn(
              index: 1,
              child: LammaButton(
                label: '🎙️  ${l10n.tabLive}  +',
                loading: _creating,
                onPressed: _creating ? null : _create,
              ),
            ),
            const SizedBox(height: 10),
            StaggerIn(
              index: 2,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _code,
                      textCapitalization: TextCapitalization.characters,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(hintText: 'CODE', isDense: true),
                      onSubmitted: (v) => _join(v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  LammaButton(
                    label: '↵',
                    kind: LammaButtonKind.secondary,
                    expand: false,
                    size: LammaButtonSize.md,
                    onPressed: () => _join(_code.text),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (mine.value?.isNotEmpty ?? false) ...[
              Text('🏠', style: LammaType.displaySm.copyWith(color: c.textPrimary)),
              const SizedBox(height: 8),
              for (final (i, r) in mine.value!.indexed)
                StaggerIn(
                  index: i,
                  child: _RoomTile(room: r),
                ),
            ],
            if (publicOn && (public.value?.items.isNotEmpty ?? false)) ...[
              const SizedBox(height: 12),
              Text('🌍', style: LammaType.displaySm.copyWith(color: c.textPrimary)),
              const SizedBox(height: 8),
              for (final (i, r) in public.value!.items.indexed)
                StaggerIn(
                  index: i,
                  child: _RoomTile(room: r),
                ),
            ],
            if ((mine.value?.isEmpty ?? true) && (public.value?.items.isEmpty ?? true))
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Column(
                  children: [
                    const Mascot(size: 100, mood: MascotMood.idle),
                    const SizedBox(height: 8),
                    Text(
                      l10n.emptyRooms,
                      style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  void _join(String code) {
    final v = code.trim().toUpperCase();
    if (v.isEmpty) return;
    context.push(Routes.roomByCode(v));
  }
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({required this.room});

  final RoomSummary room;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final live = room.status == 'IN_MATCH';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlowCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        onTap: () => context.push(Routes.room(room.id)),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(shape: BoxShape.circle, color: live ? c.coral : c.correct),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    room.title ?? room.code,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${room.code} · 👥 ${room.members}',
                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                    textDirection: TextDirection.ltr,
                  ),
                ],
              ),
            ),
            if (room.myRole == 'HOST') const Text('👑'),
            Icon(Icons.chevron_right_rounded, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}
