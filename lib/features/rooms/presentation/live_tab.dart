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
import '../../social/data/social_repository.dart';
import '../../social/presentation/friends_strip.dart';
import '../data/rooms_repository.dart';
import '../domain/room_models.dart';

/// The Together tab (لمّة): everything played with other people — Showdown,
/// rooms and friends.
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

  void _join(String code) {
    final v = code.trim().toUpperCase();
    if (v.isEmpty) return;
    context.push(Routes.roomByCode(v));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final showdownOn = ref.watch(flagProvider(FlagKeys.showdown));
    final roomsOn = ref.watch(flagProvider(FlagKeys.rooms));
    final publicOn = ref.watch(flagProvider(FlagKeys.publicRooms));
    final mine = roomsOn ? (ref.watch(myRoomsProvider).value ?? const []) : const <RoomSummary>[];
    final public = roomsOn && publicOn
        ? (ref.watch(publicRoomsProvider).value?.items ?? const [])
        : const <RoomSummary>[];
    return RefreshIndicator(
      color: c.saffron,
      backgroundColor: c.surface,
      onRefresh: () async {
        ref
          ..invalidate(myRoomsProvider)
          ..invalidate(publicRoomsProvider)
          ..read(socialVersionProvider.notifier).bump();
        await ref.read(myRoomsProvider.future);
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: LammaSpace.xxl),
        children: [
          PageHeader(title: l10n.tabLive),
          if (showdownOn)
            _Gutter(
              child: StaggerIn(
                index: 0,
                child: FeatureCard(
                  emoji: '⚔️',
                  hero: true,
                  accent: c.coral,
                  title: l10n.showdownTitle,
                  subtitle: l10n.showdownSubtitle,
                  onTap: () => context.push(Routes.showdown),
                ),
              ),
            ),
          if (roomsOn) ...[
            const SizedBox(height: LammaSpace.lg),
            _Gutter(
              child: StaggerIn(
                index: 1,
                child: LammaButton(
                  label: l10n.createRoom,
                  icon: const Icon(Icons.add_rounded),
                  loading: _creating,
                  onPressed: _creating ? null : _create,
                ),
              ),
            ),
            const SizedBox(height: LammaSpace.md),
            _Gutter(
              child: StaggerIn(
                index: 2,
                child: Row(
                  // Top-aligned so the button's face lines up with the field; its lip hangs below.
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _code,
                        textCapitalization: TextCapitalization.characters,
                        textDirection: TextDirection.ltr,
                        textInputAction: TextInputAction.go,
                        decoration: InputDecoration(
                          hintText: l10n.roomCode,
                          isDense: true,
                          prefixIcon: const Icon(Icons.tag_rounded),
                        ),
                        onSubmitted: _join,
                      ),
                    ),
                    const SizedBox(width: LammaSpace.sm),
                    LammaButton(
                      label: l10n.join,
                      kind: LammaButtonKind.secondary,
                      expand: false,
                      onPressed: () => _join(_code.text),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: LammaSpace.xl),
          const FriendsStrip(),
          if (mine.isNotEmpty) ...[
            const SizedBox(height: LammaSpace.xl),
            SectionHeader(title: l10n.myRooms),
            const SizedBox(height: LammaSpace.sm),
            for (final (i, r) in mine.indexed)
              _Gutter(
                child: StaggerIn(
                  index: i,
                  child: _RoomTile(room: r),
                ),
              ),
          ],
          if (public.isNotEmpty) ...[
            const SizedBox(height: LammaSpace.lg),
            SectionHeader(title: l10n.publicRooms),
            const SizedBox(height: LammaSpace.sm),
            for (final (i, r) in public.indexed)
              _Gutter(
                child: StaggerIn(
                  index: i,
                  child: _RoomTile(room: r),
                ),
              ),
          ],
          if (roomsOn && mine.isEmpty && public.isEmpty)
            EmptyState(mascotSize: 80, title: l10n.emptyRooms),
        ],
      ),
    );
  }
}

class _Gutter extends StatelessWidget {
  const _Gutter({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
    child: child,
  );
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({required this.room});

  final RoomSummary room;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final live = room.status == 'IN_MATCH';
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.sm),
      child: GlowCard(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
        onTap: () => context.push(Routes.room(room.id)),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(shape: BoxShape.circle, color: live ? c.coral : c.correct),
            ),
            const SizedBox(width: LammaSpace.md),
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
                  Row(
                    children: [
                      Text(
                        room.code,
                        style: LammaType.labelMd.copyWith(color: c.textSecondary),
                        textDirection: TextDirection.ltr,
                      ),
                      const SizedBox(width: LammaSpace.sm),
                      Icon(Icons.group_rounded, size: 14, color: c.textSecondary),
                      const SizedBox(width: LammaSpace.xs),
                      Text(
                        '${room.members}',
                        style: LammaType.labelMd.copyWith(color: c.textSecondary),
                      ),
                    ],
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
