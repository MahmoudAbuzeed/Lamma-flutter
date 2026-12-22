import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/network/paged.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/moderation_repository.dart';
import '../domain/moderation_models.dart';
import 'moderate_sheet.dart';

/// A super admin's tools: every open room (private and unlisted too) to watch unseen, and
/// the blocked and warned players (handoff 12.1).
class ModerationScreen extends ConsumerWidget {
  const ModerationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final repo = ref.watch(moderationRepositoryProvider);
    return DefaultTabController(
      length: 3,
      child: LammaScaffold(
        appBar: LammaAppBar(
          title: l10n.moderation,
          bottom: TabBar(
            tabs: [
              Tab(text: l10n.modTabRooms),
              Tab(text: l10n.modTabBlocked),
              Tab(text: l10n.modTabWarned),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ModPagedList<ModRoom>(
              key: const PageStorageKey('mod-rooms'),
              load: (search, cursor) => repo.rooms(search: search, cursor: cursor),
              empty: l10n.modNoRooms,
              item: (context, r, _) => _RoomRow(room: r),
            ),
            ModPagedList<BannedUser>(
              key: const PageStorageKey('mod-banned'),
              load: (search, cursor) => repo.banned(search: search, cursor: cursor),
              empty: l10n.modNoBlocked,
              item: (context, u, reload) => _PersonRow(
                id: u.id,
                name: u.name,
                avatarUrl: u.avatarUrl,
                line: u.banReason?.trim().isNotEmpty ?? false
                    ? u.banReason!.trim()
                    : l10n.modWarningCount(u.warningCount),
                blocked: true,
                onChanged: reload,
              ),
            ),
            ModPagedList<WarnedUser>(
              key: const PageStorageKey('mod-warned'),
              load: (search, cursor) => repo.warned(search: search, cursor: cursor),
              empty: l10n.modNoWarned,
              item: (context, u, reload) => _PersonRow(
                id: u.id,
                name: u.name,
                avatarUrl: u.avatarUrl,
                line: l10n.modWarningCount(u.warningCount),
                blocked: u.isBanned,
                onChanged: reload,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A searchable list read a page at a time; pull to read it again.
class ModPagedList<T> extends StatefulWidget {
  const ModPagedList({required this.load, required this.item, required this.empty, super.key});

  final Future<Paged<T>> Function(String? search, String? cursor) load;

  /// Builds a row; the callback reads the list again after a change.
  final Widget Function(BuildContext context, T item, VoidCallback reload) item;
  final String empty;

  @override
  State<ModPagedList<T>> createState() => _ModPagedListState<T>();
}

class _ModPagedListState<T> extends State<ModPagedList<T>> with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  Timer? _debounce;
  Paged<T>? _page;
  Object? _error;
  bool _loading = false;

  /// Answers to an older search are dropped.
  int _gen = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.load(_search.text, null);
      if (mounted && gen == _gen) setState(() => _page = page);
    } catch (e) {
      if (mounted && gen == _gen) setState(() => _error = e);
    } finally {
      if (mounted && gen == _gen) setState(() => _loading = false);
    }
  }

  Future<void> _more() async {
    final page = _page;
    if (page == null || !page.hasMore || _loading) return;
    final gen = _gen;
    setState(() => _loading = true);
    try {
      final next = await widget.load(_search.text, page.nextCursor);
      if (mounted && gen == _gen) setState(() => _page = page.append(next));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted && gen == _gen) setState(() => _loading = false);
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _reload);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.colors;
    final page = _page;
    final items = page?.items ?? <T>[];
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        children: [
          SearchField.live(controller: _search, onChanged: _onSearch, hint: context.l10n.search),
          const SizedBox(height: LammaSpace.md),
          if (_error != null && page == null)
            Text(
              describeError(context, _error!),
              style: LammaType.bodyMd.copyWith(color: c.wrong),
              textAlign: TextAlign.center,
            )
          else if (page != null && items.isEmpty)
            EmptyState(title: widget.empty, mood: MascotMood.sleepy)
          else
            for (final it in items) widget.item(context, it, _reload),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(LammaSpace.lg),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (page?.hasMore ?? false)
            TextButton(onPressed: _more, child: Text(context.l10n.loadMore)),
        ],
      ),
    );
  }
}

class _RoomRow extends StatelessWidget {
  const _RoomRow({required this.room});

  final ModRoom room;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final title = (room.title?.trim().isNotEmpty ?? false)
        ? room.title!.trim()
        : l10n.lobbyRoomOf(room.host?.name ?? '');
    final tags = [
      room.isPublic ? l10n.modPublic : l10n.modPrivate,
      if (!room.isPublic && !room.listed) l10n.modUnlisted,
      if (room.callActive) l10n.modInCall,
      if (room.watch != null) l10n.modReported,
      ?room.match?.label,
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.sm),
      child: GlowCard(
        padding: const EdgeInsets.all(LammaSpace.md),
        onTap: room.watch == null ? null : () => context.push(Routes.modWatch(room.id)),
        child: Row(
          children: [
            Icon(
              room.isPublic ? LammaIcons.users : LammaIcons.lock,
              color: room.status == 'IN_MATCH' ? c.coral : c.textSecondary,
            ),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${room.host?.name ?? ''} · ${l10n.modMembers(room.members)}',
                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    tags.join(' · '),
                    style: LammaType.labelSm.copyWith(color: c.textMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (room.watch != null) ...[
              const SizedBox(width: LammaSpace.sm),
              LammaButton(
                key: ValueKey('mod-watch-${room.id}'),
                label: l10n.modWatch,
                icon: const Icon(LammaIcons.eye),
                size: LammaButtonSize.md,
                expand: false,
                kind: LammaButtonKind.secondary,
                onPressed: () => context.push(Routes.modWatch(room.id)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.id,
    required this.name,
    required this.line,
    required this.blocked,
    required this.onChanged,
    this.avatarUrl,
  });

  final String id;
  final String name;
  final String? avatarUrl;
  final String line;
  final bool blocked;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.sm),
      child: GlowCard(
        padding: const EdgeInsets.all(LammaSpace.md),
        onTap: () => showModerateSheet(
          context,
          userId: id,
          name: name,
          avatarUrl: avatarUrl,
          onChanged: onChanged,
        ),
        child: Row(
          children: [
            UserAvatar(name: name, imageUrl: avatarUrl, size: 40),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    line,
                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (blocked) Icon(LammaIcons.block, color: c.wrong, size: LammaIconSize.md),
            const SizedBox(width: LammaSpace.xs),
            Icon(LammaIcons.chevronEnd, color: c.textMuted, size: LammaIconSize.md),
          ],
        ),
      ),
    );
  }
}
