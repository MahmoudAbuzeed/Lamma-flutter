import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/social_repository.dart';
import '../domain/social_models.dart';
import 'friend_widgets.dart';

/// Friends with presence, pending requests, user search and the invite link.
/// Opened from a friend link (`/f/<code>`), it accepts [inviteCode] first.
class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key, this.inviteCode});

  final String? inviteCode;

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    final code = widget.inviteCode;
    if (code != null && code.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _acceptInvite(code));
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _acceptInvite(String code) async {
    try {
      final res = await ref.read(socialRepositoryProvider).acceptInviteLink(code);
      ref.read(socialVersionProvider.notifier).bump();
      if (!mounted) return;
      final friend = res['friend'];
      final name = friend is Map ? friend['name'] as String? : null;
      final l10n = context.l10n;
      showToast(
        context,
        name == null || name.isEmpty ? l10n.inviteAcceptedNoName : l10n.inviteAccepted(name),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _run(Future<void> Function() f) async {
    try {
      await f();
      ref.read(socialVersionProvider.notifier).bump();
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
    final incoming = requests.value?.incoming.length ?? 0;
    return DefaultTabController(
      length: 2,
      initialIndex: incoming > 0 ? 1 : 0,
      child: LammaScaffold(
        appBar: LammaAppBar(
          title: l10n.friends,
          actions: [
            IconButton(
              tooltip: l10n.inviteFriends,
              onPressed: () => shareFriendInvite(context, ref),
              icon: const Icon(Icons.person_add_alt_1_rounded),
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: l10n.friends),
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l10n.requests),
                    if (incoming > 0) ...[
                      const SizedBox(width: LammaSpace.xs),
                      CountBadge(count: incoming),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(
              padding: const EdgeInsets.all(LammaSpace.gutter),
              children: [
                SearchField.live(
                  controller: _search,
                  hint: l10n.findByUsername,
                  onChanged: (v) => setState(() => _query = v),
                ),
                if (_query.trim().length >= 2) ...[
                  const SizedBox(height: LammaSpace.sm),
                  for (final u in results.value ?? const <Friend>[])
                    FriendRow(
                      friend: u,
                      showPresence: false,
                      trailing: IconButton(
                        tooltip: l10n.addFriend,
                        icon: Icon(Icons.person_add_rounded, color: c.saffronText),
                        onPressed: () => _run(() => repo.sendRequest(userId: u.id)),
                      ),
                    ),
                  const Divider(),
                ],
                const SizedBox(height: LammaSpace.sm),
                ...friends.when(
                  loading: () => [const Center(child: CircularProgressIndicator())],
                  error: (e, _) => [Text(describeError(context, e))],
                  data: (list) => list.isEmpty
                      ? [
                          EmptyState(
                            title: l10n.noFriendsYet,
                            actionLabel: l10n.inviteFriends,
                            actionIcon: Icons.share_rounded,
                            onAction: () => shareFriendInvite(context, ref),
                          ),
                        ]
                      : [
                          for (final (i, f) in ([
                            ...list,
                          ]..sort((a, b) => a.presenceRank.compareTo(b.presenceRank))).indexed)
                            StaggerIn(
                              index: i,
                              child: FriendRow(
                                friend: f,
                                trailing: PopupMenuButton<String>(
                                  icon: Icon(Icons.more_vert_rounded, color: c.textMuted),
                                  onSelected: (v) => _run(
                                    () => v == 'block' ? repo.block(f.id) : repo.unfriend(f.id),
                                  ),
                                  itemBuilder: (_) => [
                                    PopupMenuItem(
                                      value: 'unfriend',
                                      child: ListTile(
                                        leading: const Icon(Icons.person_remove_rounded),
                                        title: Text(l10n.unfriend),
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'block',
                                      child: ListTile(
                                        leading: Icon(Icons.block_rounded, color: c.wrong),
                                        title: Text(l10n.block),
                                      ),
                                    ),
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
                  if (r.incoming.isEmpty && r.outgoing.isEmpty)
                    EmptyState(mood: MascotMood.sleepy, title: l10n.noRequests),
                  if (r.incoming.isNotEmpty)
                    RowGroup(
                      children: [
                        for (final q in r.incoming)
                          LammaListRow(
                            icon: Icons.person_rounded,
                            title: q.otherName,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: l10n.accept,
                                  icon: Icon(Icons.check_circle_rounded, color: c.correct),
                                  onPressed: () => _run(() => repo.accept(q.id)),
                                ),
                                IconButton(
                                  tooltip: l10n.decline,
                                  icon: Icon(Icons.cancel_rounded, color: c.wrong),
                                  onPressed: () => _run(() => repo.decline(q.id)),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  if (r.outgoing.isNotEmpty) ...[
                    const SizedBox(height: LammaSpace.lg),
                    RowGroup(
                      title: l10n.pending,
                      children: [
                        for (final q in r.outgoing)
                          LammaListRow(
                            icon: Icons.hourglass_top_rounded,
                            accent: c.textMuted,
                            title: q.otherName,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
