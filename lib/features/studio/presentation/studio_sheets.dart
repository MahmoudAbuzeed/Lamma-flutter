import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/studio_repository.dart';

/// Version history. Returns true when a version was restored into the draft,
/// so the editor reloads.
Future<bool> showVersionsSheet(BuildContext context, String quizId) async {
  final restored = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _VersionsSheet(quizId: quizId),
  );
  return restored ?? false;
}

class _VersionsSheet extends ConsumerStatefulWidget {
  const _VersionsSheet({required this.quizId});

  final String quizId;

  @override
  ConsumerState<_VersionsSheet> createState() => _VersionsSheetState();
}

class _VersionsSheetState extends ConsumerState<_VersionsSheet> {
  int? _busy;

  Future<void> _restore(int n) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.restoreConfirm(n)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.restore)),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = n);
    try {
      await ref.read(studioRepositoryProvider).restoreVersion(widget.quizId, n);
      ref.invalidate(quizVersionsProvider(widget.quizId));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = null);
        showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final versions = ref.watch(quizVersionsProvider(widget.quizId));
    final dateFmt = DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag());
    return _SheetFrame(
      emoji: '🕰',
      title: l10n.versions,
      child: versions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Text(describeError(context, e)),
        data: (list) => Column(
          children: [
            for (final v in list)
              Padding(
                padding: const EdgeInsets.only(bottom: LammaSpace.sm),
                child: GlowCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: LammaSpace.md,
                    vertical: LammaSpace.sm + 2,
                  ),
                  child: Row(
                    children: [
                      Text(
                        'v${v['version']}',
                        style: LammaType.statLg.copyWith(color: c.textPrimary),
                        textDirection: TextDirection.ltr,
                      ),
                      const SizedBox(width: LammaSpace.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: LammaSpace.sm - 2,
                              runSpacing: LammaSpace.xs,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (v['isLive'] == true) _Tag(l10n.versionLive, c.correct),
                                if (v['isDraft'] == true) _Tag(l10n.versionDraft, c.saffronText),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      LammaIcons.question,
                                      size: LammaIconSize.xs,
                                      color: c.textMuted,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      l10n.items((v['itemCount'] as num?)?.toInt() ?? 0),
                                      style: LammaType.labelSm.copyWith(color: c.textMuted),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            if ((v['changelog'] as String?)?.isNotEmpty ?? false)
                              Text(
                                v['changelog'] as String,
                                style: LammaType.bodySm.copyWith(color: c.textSecondary),
                              ),
                            if (DateTime.tryParse('${v['publishedAt'] ?? v['createdAt'] ?? ''}') !=
                                null)
                              Text(
                                dateFmt.format(
                                  DateTime.parse('${v['publishedAt'] ?? v['createdAt']}').toLocal(),
                                ),
                                style: LammaType.labelSm.copyWith(color: c.textMuted),
                              ),
                          ],
                        ),
                      ),
                      if (v['isDraft'] != true)
                        TextButton(
                          onPressed: _busy == null
                              ? () => _restore((v['version'] as num).toInt())
                              : null,
                          child: _busy == v['version']
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(l10n.restore),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Co-authors and editors: list, add by username, remove.
Future<void> showCollaboratorsSheet(BuildContext context, String quizId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _CollaboratorsSheet(quizId: quizId),
  );
}

class _CollaboratorsSheet extends ConsumerStatefulWidget {
  const _CollaboratorsSheet({required this.quizId});

  final String quizId;

  @override
  ConsumerState<_CollaboratorsSheet> createState() => _CollaboratorsSheetState();
}

class _CollaboratorsSheetState extends ConsumerState<_CollaboratorsSheet> {
  final _username = TextEditingController();
  String _role = 'CO_AUTHOR';
  bool _busy = false;

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(quizCollaboratorsProvider(widget.quizId));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final username = _username.text.trim().replaceFirst('@', '');
    if (username.isEmpty) return;
    await _run(() async {
      await ref
          .read(studioRepositoryProvider)
          .addCollaborator(widget.quizId, username: username, role: _role);
      _username.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final myId = ref.watch(authControllerProvider.select((s) => s.user?.id));
    final people = ref.watch(quizCollaboratorsProvider(widget.quizId));
    return _SheetFrame(
      emoji: '🤝',
      title: l10n.collaborators,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...people.when(
            loading: () => [const Center(child: CircularProgressIndicator())],
            error: (e, _) => [Text(describeError(context, e))],
            data: (list) => [
              for (final p in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: LammaSpace.sm),
                  child: GlowCard(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      LammaSpace.md,
                      LammaSpace.sm,
                      LammaSpace.xs,
                      LammaSpace.sm,
                    ),
                    child: Row(
                      children: [
                        UserAvatar(
                          name: p['name'] as String? ?? '',
                          imageUrl: p['avatarUrl'] as String?,
                          size: 36,
                        ),
                        const SizedBox(width: LammaSpace.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p['name']?.toString() ?? '',
                                style: LammaType.titleMd.copyWith(color: c.textPrimary),
                              ),
                              Text(
                                p['role'] == 'EDITOR' ? l10n.roleEditor : l10n.roleCoAuthor,
                                style: LammaType.labelSm.copyWith(color: c.lilac),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                          icon: Icon(
                            p['id'] == myId ? LammaIcons.signOut : LammaIcons.close,
                            size: LammaIconSize.md,
                            color: c.textMuted,
                          ),
                          onPressed: _busy
                              ? null
                              : () => _run(
                                  () => ref
                                      .read(studioRepositoryProvider)
                                      .removeCollaborator(widget.quizId, p['id'] as String),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: LammaSpace.sm),
          LammaTextField(
            label: l10n.addCollaborator,
            controller: _username,
            textDirection: TextDirection.ltr,
            prefix: const Text('@'),
            onSubmitted: (_) => _add(),
          ),
          const SizedBox(height: LammaSpace.sm),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'CO_AUTHOR', label: Text(l10n.roleCoAuthor)),
              ButtonSegment(value: 'EDITOR', label: Text(l10n.roleEditor)),
            ],
            selected: {_role},
            onSelectionChanged: (s) => setState(() => _role = s.first),
          ),
          const SizedBox(height: LammaSpace.md),
          LammaButton(
            label: l10n.addCollaborator,
            icon: const Icon(LammaIcons.userAdd),
            loading: _busy,
            onPressed: _busy ? null : _add,
          ),
        ],
      ),
    );
  }
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.emoji, required this.title, required this.child});

  final String emoji;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            LammaSpace.sm,
            LammaSpace.gutter,
            LammaSpace.lg + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  LammaEmoji(emoji, size: LammaIconSize.xl),
                  const SizedBox(width: LammaSpace.sm),
                  Expanded(
                    child: Text(title, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
                  ),
                ],
              ),
              const SizedBox(height: LammaSpace.md),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm, vertical: 2),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.18),
        shape: StadiumBorder(side: BorderSide(color: color)),
      ),
      child: Text(text, style: LammaType.labelSm.copyWith(color: color)),
    );
  }
}
