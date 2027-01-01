import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../playlists/data/playlists_repository.dart';
import '../data/community_repository.dart';

/// Heart that toggles a quiz in the user's favorites, with a pop on add.
class FavoriteButton extends ConsumerStatefulWidget {
  const FavoriteButton({required this.quizId, super.key});

  final String quizId;

  @override
  ConsumerState<FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends ConsumerState<FavoriteButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(vsync: this, duration: Motion.bouncy);

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    final l10n = context.l10n;
    ref.read(hapticsProvider).tap();
    try {
      final added = await ref.read(favoriteIdsProvider.notifier).toggle(widget.quizId);
      if (added && mounted && context.motion != MotionScale.off) {
        await _pop.forward(from: 0);
      }
      if (mounted) showToast(context, added ? l10n.addedToFavorites : l10n.removedFromFavorites);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final on = ref.watch(
      favoriteIdsProvider.select((s) => s.value?.contains(widget.quizId) ?? false),
    );
    return IconButton(
      tooltip: context.l10n.favorites,
      onPressed: _toggle,
      icon: AnimatedBuilder(
        animation: _pop,
        builder: (context, child) {
          final t = _pop.isAnimating ? Motion.overshoot.transform(_pop.value) : 1.0;
          final scale = _pop.isAnimating ? 0.6 + 0.4 * t : 1.0;
          return Transform.scale(scale: scale, child: child);
        },
        child: Icon(
          on ? LammaIcons.heartFilled : LammaIcons.heart,
          color: on ? c.wrong : c.textPrimary,
        ),
      ),
    );
  }
}

/// Five big stars, named as they're picked; sends the rating on Send and returns it.
Future<RatingResult?> showRatingSheet(BuildContext context, String quizId) {
  return showModalBottomSheet<RatingResult>(
    context: context,
    builder: (_) => _RatingSheet(quizId: quizId),
  );
}

class _RatingSheet extends ConsumerStatefulWidget {
  const _RatingSheet({required this.quizId});

  final String quizId;

  @override
  ConsumerState<_RatingSheet> createState() => _RatingSheetState();
}

class _RatingSheetState extends ConsumerState<_RatingSheet> {
  int _stars = 0;
  bool _sending = false;

  void _pick(int stars) {
    ref.read(hapticsProvider).tap();
    setState(() => _stars = stars);
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      final r = await ref.read(communityRepositoryProvider).rate(widget.quizId, _stars);
      if (mounted) Navigator.pop(context, r);
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final named = switch (_stars) {
      1 => l10n.rateStars1,
      2 => l10n.rateStars2,
      3 => l10n.rateStars3,
      4 => l10n.rateStars4,
      5 => l10n.rateStars5,
      _ => l10n.rateTapStars,
    };
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          LammaSpace.gutter,
          LammaSpace.sm,
          LammaSpace.gutter,
          LammaSpace.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.rateQuiz, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
            const SizedBox(height: LammaSpace.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= 5; i++)
                  Squishy(
                    onTap: _sending ? null : () => _pick(i),
                    semanticLabel: '$i',
                    child: Padding(
                      padding: const EdgeInsets.all(LammaSpace.xs + 2),
                      child: AnimatedScale(
                        scale: i <= _stars ? 1.15 : 1,
                        duration: Motion.snappy,
                        curve: Motion.overshoot,
                        child: Icon(
                          i <= _stars ? LammaIcons.starFilled : LammaIcons.star,
                          size: 44,
                          color: i <= _stars ? c.coin : c.textMuted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: LammaSpace.sm),
            Text(
              named,
              style: LammaType.titleMd.copyWith(color: _stars == 0 ? c.textMuted : c.textPrimary),
            ),
            const SizedBox(height: LammaSpace.lg),
            LammaButton(
              label: l10n.rateSend,
              loading: _sending,
              onPressed: _stars == 0 || _sending ? null : _send,
            ),
          ],
        ),
      ),
    );
  }
}

/// Reason chips and an optional note; returns true when the report was sent.
Future<bool> showReportSheet(
  BuildContext context, {
  required ReportTarget target,
  required String targetId,
  ReportedDrawing? drawing,
}) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ReportSheet(target: target, targetId: targetId, drawing: drawing),
  );
  if ((sent ?? false) && context.mounted) showToast(context, context.l10n.reportSent);
  return sent ?? false;
}

class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.target, required this.targetId, this.drawing});

  final ReportTarget target;
  final String targetId;
  final ReportedDrawing? drawing;

  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  final _details = TextEditingController();
  String? _reason;
  bool _sending = false;

  static const _drawingReasons = ['offensive', 'harassment', 'other'];

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  String _label(BuildContext context, String reason) {
    final l10n = context.l10n;
    return switch (reason) {
      'wrong_answer' => l10n.reasonWrongAnswer,
      'offensive' => l10n.reasonOffensive,
      'copyright' => l10n.reasonCopyright,
      'spam' => l10n.reasonSpam,
      'cheating' => l10n.reasonCheating,
      'harassment' => l10n.reasonHarassment,
      _ => l10n.reasonOther,
    };
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(communityRepositoryProvider)
          .report(
            target: widget.target,
            targetId: widget.targetId,
            reason: reason,
            details: _details.text.trim(),
            drawing: widget.drawing,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        LammaSpace.gutter,
        LammaSpace.sm,
        LammaSpace.gutter,
        LammaSpace.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.reportTitle, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
            const SizedBox(height: LammaSpace.md),
            Wrap(
              spacing: LammaSpace.sm,
              runSpacing: LammaSpace.sm,
              children: [
                for (final r in widget.drawing == null ? reportReasons : _drawingReasons)
                  ChoiceChip(
                    label: Text(_label(context, r)),
                    selected: _reason == r,
                    onSelected: (_) => setState(() => _reason = r),
                  ),
              ],
            ),
            const SizedBox(height: LammaSpace.md),
            LammaTextField(label: l10n.reportDetails, controller: _details, maxLength: 500),
            const SizedBox(height: LammaSpace.md),
            LammaButton(
              label: l10n.report,
              kind: LammaButtonKind.danger,
              loading: _sending,
              onPressed: _reason == null || _sending ? null : _send,
            ),
          ],
        ),
      ),
    );
  }
}

/// My playlists plus "new playlist"; adds [quizId] to the one picked.
Future<void> showAddToPlaylistSheet(BuildContext context, String quizId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AddToPlaylistSheet(quizId: quizId),
  );
}

class _AddToPlaylistSheet extends ConsumerStatefulWidget {
  const _AddToPlaylistSheet({required this.quizId});

  final String quizId;

  @override
  ConsumerState<_AddToPlaylistSheet> createState() => _AddToPlaylistSheetState();
}

class _AddToPlaylistSheetState extends ConsumerState<_AddToPlaylistSheet> {
  String? _busyId;

  Future<void> _addTo(Map<String, dynamic> playlist) async {
    final id = playlist['id'] as String;
    final title = playlist['title']?.toString() ?? '';
    setState(() => _busyId = id);
    final repo = ref.read(playlistsRepositoryProvider);
    try {
      // PATCH replaces the list, so read the current order first.
      final full = await repo.get(id);
      final ids = [
        for (final it in (full['items'] as List<dynamic>? ?? const []))
          ((it as Map<String, dynamic>)['quiz'] as Map<String, dynamic>?)?['id'] as String? ??
              it['quizId'] as String,
      ];
      if (!ids.contains(widget.quizId)) {
        await repo.update(id, {
          'quizIds': [...ids, widget.quizId],
        });
      }
      ref.invalidate(myPlaylistsProvider);
      if (mounted) {
        Navigator.pop(context);
        showToast(context, context.l10n.addedToPlaylist(title));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busyId = null);
        showError(context, e);
      }
    }
  }

  Future<void> _create() async {
    final l10n = context.l10n;
    final ctrl = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.newPlaylist),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(l10n.ok)),
        ],
      ),
    );
    ctrl.dispose();
    if (title == null || title.isEmpty) return;
    setState(() => _busyId = 'new');
    try {
      await ref.read(playlistsRepositoryProvider).create(title: title, quizIds: [widget.quizId]);
      ref.invalidate(myPlaylistsProvider);
      if (mounted) {
        Navigator.pop(context);
        showToast(context, l10n.addedToPlaylist(title));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busyId = null);
        showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final lists = ref.watch(myPlaylistsProvider);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            LammaSpace.sm,
            LammaSpace.gutter,
            LammaSpace.lg,
          ),
          children: [
            Text(l10n.addToPlaylist, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
            const SizedBox(height: LammaSpace.md),
            ...lists.when(
              loading: () => [const Center(child: CircularProgressIndicator())],
              error: (e, _) => [
                Text(
                  describeError(context, e),
                  style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                ),
              ],
              data: (items) => [
                for (final p in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: LammaSpace.sm),
                    child: GlowCard(
                      onTap: _busyId == null ? () => _addTo(p) : null,
                      padding: const EdgeInsets.all(LammaSpace.md),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: ShapeDecoration(
                              color: c.surfaceGlass,
                              shape: LammaShape.squircle(
                                LammaRadius.inner(LammaRadius.lg, LammaSpace.md),
                              ),
                            ),
                            child: const LammaEmoji('📚', size: LammaIconSize.lg),
                          ),
                          const SizedBox(width: LammaSpace.md),
                          Expanded(
                            child: EmojiText(
                              p['title']?.toString() ?? '',
                              style: LammaType.titleMd.copyWith(color: c.textPrimary),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (_busyId == p['id'])
                            const SizedBox.square(
                              dimension: LammaIconSize.md,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: LammaSpace.xs),
            LammaButton(
              label: l10n.newPlaylist,
              icon: const Icon(LammaIcons.add),
              kind: LammaButtonKind.secondary,
              loading: _busyId == 'new',
              onPressed: _busyId == null ? _create : null,
            ),
          ],
        ),
      ),
    );
  }
}
