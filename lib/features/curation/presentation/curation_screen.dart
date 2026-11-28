import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_style.dart';
import '../../../shared/widgets/widgets.dart';
import '../../discover/data/discover_repository.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../data/curation_repository.dart';

/// Curators and editors pick quizzes out of the Lab; anyone can apply to
/// curate a subcategory.
class CurationScreen extends ConsumerWidget {
  const CurationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final roles = ref.watch(curationRolesProvider);
    return LammaScaffold(
      accent: c.correct,
      appBar: LammaAppBar(title: l10n.curation),
      body: roles.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: _ErrorText(e)),
        data: (r) => RefreshIndicator(
          color: c.saffron,
          backgroundColor: c.surface,
          onRefresh: () async {
            ref
              ..invalidate(curationRolesProvider)
              ..invalidate(curationQueueProvider)
              ..invalidate(reviewQueueProvider);
            await ref.read(curationRolesProvider.future);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              LammaSpace.gutter,
              0,
              LammaSpace.gutter,
              LammaSpace.xxl,
            ),
            children: [
              if (r.hasRole) ...[
                _Roles(roles: r),
                if (r.isAdmin) ...[const SizedBox(height: LammaSpace.md), const _ReviewEntry()],
                const SizedBox(height: LammaSpace.xxl),
                Row(
                  children: [
                    const LammaEmoji('🧪', size: LammaIconSize.lg),
                    const SizedBox(width: LammaSpace.sm),
                    Expanded(
                      child: Text(
                        l10n.curationQueue,
                        style: LammaType.displaySm.copyWith(color: c.textPrimary),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: LammaSpace.md),
                _Queue(roles: r),
                const SizedBox(height: LammaSpace.xxl),
              ],
              const _ApplyCard(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Admins: the players' packs waiting for a decision.
class _ReviewEntry extends ConsumerWidget {
  const _ReviewEntry();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final waiting = ref.watch(reviewQueueProvider).value?.items.length ?? 0;
    return LammaListRow(
      icon: LammaIcons.leaf,
      accent: context.colors.correct,
      title: context.l10n.reviewPacks,
      badge: waiting,
      onTap: () => context.push(Routes.reviewQueue),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.error);

  final Object error;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(LammaSpace.xl),
    child: Text(
      describeError(context, error),
      style: LammaType.bodyMd.copyWith(color: context.colors.textSecondary),
      textAlign: TextAlign.center,
    ),
  );
}

/// A picture on a small tinted tile, the lead of a paper row.
class _ArtTile extends StatelessWidget {
  const _ArtTile(this.emoji, {this.color});

  final String emoji;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    alignment: Alignment.center,
    decoration: ShapeDecoration(
      color: color ?? context.colors.surfaceGlass,
      shape: LammaShape.squircle(LammaRadius.inner(LammaRadius.lg, LammaSpace.md)),
    ),
    child: LammaEmoji(emoji, size: 28),
  );
}

class _Roles extends StatelessWidget {
  const _Roles({required this.roles});

  final CurationRoles roles;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    String name(Map<String, dynamic>? m) =>
        m == null ? '' : '${arabic ? m['nameAr'] : m['nameEn']}';
    final comma = arabic ? '، ' : ', ';
    final rows = [
      if (roles.isAdmin) const _RoleRow(emoji: '🛡️', title: 'Admin'),
      if (roles.curatorOf.isNotEmpty)
        _RoleRow(
          emoji: '🌱',
          title: l10n.curatorOf,
          detail: roles.curatorOf
              .map((x) => name(x['subcategory'] as Map<String, dynamic>?))
              .join(comma),
        ),
      if (roles.editorOf.isNotEmpty)
        _RoleRow(
          emoji: '✍️',
          title: l10n.editorOf,
          detail: roles.editorOf
              .map((x) => name(x['category'] as Map<String, dynamic>?))
              .join(comma),
        ),
    ];
    return GlowCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, row) in rows.indexed) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                color: c.hairline,
                indent: LammaSpace.md,
                endIndent: LammaSpace.md,
              ),
            row,
          ],
        ],
      ),
    );
  }
}

/// One role: what it is and, for curators and editors, the topics it covers.
class _RoleRow extends StatelessWidget {
  const _RoleRow({required this.emoji, required this.title, this.detail});

  final String emoji;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final detail = this.detail;
    return Padding(
      padding: const EdgeInsets.all(LammaSpace.md),
      child: Row(
        children: [
          _ArtTile(emoji),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: detail == null
                      ? LammaType.titleMd.copyWith(color: c.textPrimary)
                      : LammaType.labelMd.copyWith(color: c.textSecondary),
                ),
                if (detail != null)
                  Text(detail, style: LammaType.titleMd.copyWith(color: c.textPrimary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Queue extends ConsumerWidget {
  const _Queue({required this.roles});

  final CurationRoles roles;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final queue = ref.watch(curationQueueProvider);
    return queue.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(LammaSpace.xl),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => _ErrorText(e),
      data: (page) => page.items.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: LammaSpace.xl),
              child: Column(
                children: [
                  const Mascot(size: 80, mood: MascotMood.sleepy),
                  const SizedBox(height: LammaSpace.sm),
                  Text(context.l10n.noData, style: LammaType.labelMd.copyWith(color: c.textMuted)),
                ],
              ),
            )
          : Column(
              children: [
                for (final (i, q) in page.items.indexed) ...[
                  if (i > 0) const SizedBox(height: LammaSpace.md),
                  StaggerIn(
                    index: i,
                    child: _QueueRow(quiz: q, pickTypes: roles.pickTypes),
                  ),
                ],
              ],
            ),
    );
  }
}

class _QueueRow extends ConsumerStatefulWidget {
  const _QueueRow({required this.quiz, required this.pickTypes});

  final Map<String, dynamic> quiz;
  final List<String> pickTypes;

  @override
  ConsumerState<_QueueRow> createState() => _QueueRowState();
}

class _QueueRowState extends ConsumerState<_QueueRow> {
  String? _busy;

  Future<void> _pick(String type) async {
    setState(() => _busy = type);
    try {
      await ref.read(curationRepositoryProvider).pick(widget.quiz['id'] as String, type: type);
      ref.invalidate(curationQueueProvider);
      if (mounted) showToast(context, context.l10n.picked);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final q = widget.quiz;
    final format = QuizFormat.fromWire(q['format'] as String?);
    final author = (q['author'] as Map<String, dynamic>?)?['name']?.toString() ?? '';
    final status = q['status']?.toString() ?? '';
    final plays = (q['plays'] as num?)?.toInt() ?? 0;
    (String, String) pick(String type) => switch (type) {
      'CURATOR' => ('🌱', l10n.pickCurator),
      'EDITOR' => ('✍️', l10n.pickEditor),
      _ => ('⭐', l10n.pickFeatured),
    };
    final statusLabel = switch (status) {
      'DRAFT' => l10n.versionDraft,
      'REVIEW' => l10n.statusReview,
      'LAB' => l10n.statusLab,
      'CURATOR_PICK' => l10n.pickCurator,
      'EDITOR_PICK' => l10n.pickEditor,
      'FEATURED' => l10n.pickFeatured,
      'UNLISTED' => l10n.statusUnlisted,
      'REMOVED' => l10n.statusRemoved,
      _ => status,
    };
    return GlowCard(
      onTap: () => context.push(Routes.quiz(q['id'] as String)),
      padding: const EdgeInsets.all(LammaSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _ArtTile(
                format.emoji,
                color: Color.alphaBlend(
                  context.pane(formatHue(format)).top.withValues(alpha: 0.12),
                  c.surface,
                ),
              ),
              const SizedBox(width: LammaSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    EmojiText(
                      q['title']?.toString() ?? '',
                      style: LammaType.titleMd.copyWith(color: c.textPrimary),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: LammaSpace.md,
                      runSpacing: LammaSpace.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (author.isNotEmpty) _Meta(icon: LammaIcons.user, text: author),
                        _Meta(icon: LammaIcons.playCircle, text: l10n.plays(plays)),
                        if (statusLabel.isNotEmpty)
                          DecoratedBox(
                            decoration: ShapeDecoration(
                              color: c.surfaceGlass,
                              shape: StadiumBorder(side: BorderSide(color: c.hairline)),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: LammaSpace.sm,
                                vertical: 2,
                              ),
                              child: Text(
                                statusLabel,
                                style: LammaType.labelSm.copyWith(color: c.textSecondary),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if ((q['reviewNotes'] as String?)?.isNotEmpty ?? false) ...[
            const SizedBox(height: LammaSpace.sm),
            Text(
              q['reviewNotes'] as String,
              style: LammaType.bodySm.copyWith(color: c.saffronText),
            ),
          ],
          const SizedBox(height: LammaSpace.md),
          Wrap(
            spacing: LammaSpace.sm,
            runSpacing: LammaSpace.sm,
            children: [
              for (final t in widget.pickTypes)
                ActionChip(
                  label: Text(pick(t).$2),
                  onPressed: _busy == null ? () => _pick(t) : null,
                  avatar: _busy == t
                      ? const SizedBox.square(
                          dimension: LammaIconSize.xs,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : LammaEmoji(pick(t).$1, size: LammaIconSize.md),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A small fact under a queue title: who wrote it, how often it was played.
class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: LammaIconSize.xs, color: c.textMuted),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            text,
            style: LammaType.labelSm.copyWith(color: c.textMuted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _ApplyCard extends ConsumerStatefulWidget {
  const _ApplyCard();

  @override
  ConsumerState<_ApplyCard> createState() => _ApplyCardState();
}

class _ApplyCardState extends ConsumerState<_ApplyCard> {
  final _note = TextEditingController();
  String? _subcategoryId;
  bool _sending = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    final sub = _subcategoryId;
    if (sub == null || _note.text.trim().isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref.read(curationRepositoryProvider).apply(subcategoryId: sub, note: _note.text.trim());
      _note.clear();
      if (mounted) showToast(context, context.l10n.applied);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final options = [
      for (final cat in categories)
        for (final s in cat.subcategories)
          DropdownMenuEntry(
            value: s.id,
            label: '${cat.localized(arabic)} › ${s.localized(arabic)}',
            leadingIcon: cat.icon == null || cat.icon!.isEmpty
                ? null
                : LammaEmoji(cat.icon!, size: LammaIconSize.md),
          ),
    ];
    return GlowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.applyCurator, style: LammaType.titleLg.copyWith(color: c.textPrimary)),
          const SizedBox(height: LammaSpace.md),
          DropdownMenu<String>(
            expandedInsets: EdgeInsets.zero,
            enableFilter: true,
            requestFocusOnTap: true,
            label: Text(l10n.categories),
            dropdownMenuEntries: options,
            onSelected: (v) => setState(() => _subcategoryId = v),
          ),
          const SizedBox(height: LammaSpace.md),
          LammaTextField(label: l10n.applyNote, controller: _note, maxLength: 500),
          const SizedBox(height: LammaSpace.md),
          ListenableBuilder(
            listenable: _note,
            builder: (context, _) => LammaButton(
              label: l10n.applyCurator,
              loading: _sending,
              onPressed: _subcategoryId == null || _note.text.trim().isEmpty || _sending
                  ? null
                  : _apply,
            ),
          ),
        ],
      ),
    );
  }
}
