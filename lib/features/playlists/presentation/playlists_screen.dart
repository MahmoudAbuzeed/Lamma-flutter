import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/playlists_repository.dart';

/// My playlists: create, open, remove. Quizzes are added from the quiz detail menu.
class PlaylistsScreen extends ConsumerWidget {
  const PlaylistsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final lists = ref.watch(myPlaylistsProvider);
    return LammaScaffold(
      appBar: AppBar(title: const Text('📚'), backgroundColor: Colors.transparent),
      body: lists.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(describeError(context, e))),
        data: (items) => ListView(
          padding: const EdgeInsets.all(LammaSpace.gutter),
          children: [
            LammaButton(
              label: '+',
              onPressed: () async {
                final ctrl = TextEditingController();
                final title = await showDialog<String>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('📚'),
                    content: TextField(controller: ctrl, autofocus: true),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.l10n.cancel)),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                        child: Text(ctx.l10n.ok),
                      ),
                    ],
                  ),
                );
                if (title == null || title.isEmpty) return;
                try {
                  await ref.read(playlistsRepositoryProvider).create(title: title);
                  ref.invalidate(myPlaylistsProvider);
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
            ),
            const SizedBox(height: 12),
            for (final (i, p) in items.indexed)
              StaggerIn(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GlowCard(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        const Text('📚', style: TextStyle(fontSize: 20)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p['title']?.toString() ?? '',
                                style: LammaType.titleMd.copyWith(color: c.textPrimary),
                              ),
                              Text(
                                '${(p['quizIds'] as List?)?.length ?? (p['quizzes'] as List?)?.length ?? 0}',
                                style: LammaType.labelMd.copyWith(color: c.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        for (final q in ((p['quizzes'] as List?) ?? const []).take(1))
                          TextButton(
                            onPressed: () => context.push(Routes.quiz((q as Map)['id'] as String)),
                            child: Text(l10n.play),
                          ),
                        IconButton(
                          icon: Icon(Icons.delete_outline_rounded, color: c.textMuted),
                          onPressed: () async {
                            await ref.read(playlistsRepositoryProvider).delete(p['id'] as String);
                            ref.invalidate(myPlaylistsProvider);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (items.isEmpty) const Center(child: Mascot(size: 100, mood: MascotMood.idle)),
          ],
        ),
      ),
    );
  }
}
