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

  static const double _playSize = 36;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final lists = ref.watch(myPlaylistsProvider);
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.playlists),
      body: lists.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(LammaSpace.xl),
            child: Text(
              describeError(context, e),
              style: LammaType.bodyMd.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (items) => ListView(
          padding: const EdgeInsets.all(LammaSpace.gutter),
          children: [
            LammaButton(
              label: l10n.newPlaylist,
              icon: const Icon(LammaIcons.add),
              size: LammaButtonSize.md,
              onPressed: () async {
                final ctrl = TextEditingController();
                final title = await showDialog<String>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(l10n.newPlaylist),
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
            const SizedBox(height: LammaSpace.lg),
            for (final (i, p) in items.indexed)
              StaggerIn(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: LammaSpace.md),
                  child: GlowCard(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      LammaSpace.md,
                      LammaSpace.md,
                      LammaSpace.xs,
                      LammaSpace.md,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: ShapeDecoration(
                            color: c.surfaceGlass,
                            shape: LammaShape.squircle(
                              LammaRadius.inner(LammaRadius.lg, LammaSpace.md),
                            ),
                          ),
                          child: const LammaEmoji('📚', size: 28),
                        ),
                        const SizedBox(width: LammaSpace.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              EmojiText(
                                p['title']?.toString() ?? '',
                                style: LammaType.titleMd.copyWith(color: c.textPrimary),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const LammaEmoji('🧩', size: LammaIconSize.xs),
                                  const SizedBox(width: LammaSpace.xs),
                                  Text(
                                    '${(p['quizIds'] as List?)?.length ?? (p['quizzes'] as List?)?.length ?? 0}',
                                    textDirection: TextDirection.ltr,
                                    style: LammaType.statSm.copyWith(color: c.textSecondary),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        for (final q in ((p['quizzes'] as List?) ?? const []).take(1))
                          IconButton(
                            tooltip: l10n.play,
                            iconSize: _playSize,
                            padding: const EdgeInsets.all(6),
                            onPressed: () => context.push(Routes.quiz((q as Map)['id'] as String)),
                            icon: DecoratedBox(
                              decoration: ShapeDecoration(
                                color: c.saffron,
                                shape: const CircleBorder(),
                              ),
                              child: SizedBox.square(
                                dimension: _playSize,
                                child: Icon(
                                  LammaIcons.play,
                                  size: LammaIconSize.sm,
                                  color: c.onSaffron,
                                ),
                              ),
                            ),
                          ),
                        IconButton(
                          tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                          icon: Icon(LammaIcons.delete, size: LammaIconSize.md, color: c.textMuted),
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
            if (items.isEmpty) EmptyState(title: l10n.noData),
          ],
        ),
      ),
    );
  }
}
