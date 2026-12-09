import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/social_repository.dart';
import 'friend_widgets.dart';

/// The people I blocked, each with a way to take the block back
/// (Settings → Blocked people).
class BlockedUsersScreen extends ConsumerWidget {
  const BlockedUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final blocked = ref.watch(blockedUsersProvider);
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.blockedUsers),
      body: blocked.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(describeError(context, e))),
        data: (people) => people.isEmpty
            ? Center(child: EmptyState(title: l10n.blockedEmpty))
            : ListView(
                padding: const EdgeInsets.all(LammaSpace.gutter),
                children: [
                  for (final f in people)
                    FriendRow(
                      friend: f,
                      showPresence: false,
                      trailing: TextButton(
                        onPressed: () async {
                          try {
                            await ref.read(blockedUsersProvider.notifier).unblock(f.id);
                          } catch (e) {
                            if (context.mounted) showError(context, e);
                          }
                        },
                        child: Text(l10n.unblock),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
