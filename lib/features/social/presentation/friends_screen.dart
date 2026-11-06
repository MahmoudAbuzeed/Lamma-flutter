import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/social_repository.dart';
import '../domain/social_models.dart';

/// Friends with presence, pending requests, user search and the invite link.
class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() f) async {
    try {
      await f();
      ref.read(socialVersionProvider.notifier).bump();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _shareInvite() async {
    try {
      final res = await ref.read(socialRepositoryProvider).createInviteLink();
      final link = res['link']?.toString();
      if (link != null) await SharePlus.instance.share(ShareParams(text: link));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final friends = ref.watch(friendsProvider);
    final requests = ref.watch(friendRequestsProvider);
    final results = ref.watch(userSearchProvider(_query));
    final repo = ref.read(socialRepositoryProvider);
    return DefaultTabController(
      length: 2,
      child: LammaScaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: const Text('🤝'),
          actions: [IconButton(onPressed: _shareInvite, icon: const Icon(Icons.share_rounded))],
          bottom: TabBar(
            tabs: [
              const Tab(text: '👥'),
              Tab(text: '📨 ${requests.value?.incoming.length ?? 0}'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(
              padding: const EdgeInsets.all(LammaSpace.gutter),
              children: [
                TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    hintText: '@${l10n.username}',
                    isDense: true,
                    prefixIcon: const Icon(Icons.person_search_rounded),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
                if (_query.length >= 2) ...[
                  const SizedBox(height: 8),
                  for (final u in results.value ?? const <Friend>[])
                    _FriendRow(
                      friend: u,
                      trailing: IconButton(
                        icon: const Icon(Icons.person_add_rounded),
                        onPressed: () => _run(() => repo.sendRequest(userId: u.id)),
                      ),
                    ),
                  const Divider(),
                ],
                const SizedBox(height: 8),
                ...friends.when(
                  loading: () => [const Center(child: CircularProgressIndicator())],
                  error: (e, _) => [Text(describeError(context, e))],
                  data: (list) => list.isEmpty
                      ? [const Center(child: Mascot(size: 100, mood: MascotMood.idle))]
                      : [
                          for (final (i, f) in list.indexed)
                            StaggerIn(
                              index: i,
                              child: _FriendRow(
                                friend: f,
                                trailing: PopupMenuButton<String>(
                                  onSelected: (v) => _run(
                                    () => v == 'block' ? repo.block(f.id) : repo.unfriend(f.id),
                                  ),
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(value: 'unfriend', child: Text('💔')),
                                    const PopupMenuItem(value: 'block', child: Text('🚫')),
                                  ],
                                ),
                              ),
                            ),
                        ],
                ),
              ],
            ),
            requests.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text(describeError(context, e))),
              data: (r) => ListView(
                padding: const EdgeInsets.all(LammaSpace.gutter),
                children: [
                  for (final q in r.incoming)
                    GlowCard(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              q.otherName,
                              style: LammaType.titleMd.copyWith(color: c.textPrimary),
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.check_circle_rounded, color: c.correct),
                            onPressed: () => _run(() => repo.accept(q.id)),
                          ),
                          IconButton(
                            icon: Icon(Icons.cancel_rounded, color: c.wrong),
                            onPressed: () => _run(() => repo.decline(q.id)),
                          ),
                        ],
                      ),
                    ),
                  for (final q in r.outgoing)
                    ListTile(leading: const Text('⏳'), title: Text(q.otherName)),
                  if (r.incoming.isEmpty && r.outgoing.isEmpty)
                    const Center(child: Mascot(size: 100, mood: MascotMood.sleepy)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FriendRow extends StatelessWidget {
  const _FriendRow({required this.friend, this.trailing});

  final Friend friend;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dot = switch (friend.status) {
      'online' => c.correct,
      'in_room' => c.coral,
      'in_match' => c.lilac,
      _ => c.textMuted,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GlowCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Stack(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: c.surfaceRaised,
                  child: Text(
                    friend.name.isEmpty ? '?' : friend.name.characters.first,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dot,
                      border: Border.all(color: c.surface, width: 2),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(friend.name, style: LammaType.titleMd.copyWith(color: c.textPrimary)),
                  Text(
                    '${friend.username == null ? '' : '@${friend.username} · '}✨ ${friend.xp}',
                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                    textDirection: TextDirection.ltr,
                  ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
