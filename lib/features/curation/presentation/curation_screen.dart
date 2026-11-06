import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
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
      appBar: AppBar(title: Text('🌱 ${l10n.curation}'), backgroundColor: Colors.transparent),
      body: roles.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(describeError(context, e))),
        data: (r) => RefreshIndicator(
          color: c.saffron,
          backgroundColor: c.surface,
          onRefresh: () async {
            ref
              ..invalidate(curationRolesProvider)
              ..invalidate(curationQueueProvider);
            await ref.read(curationRolesProvider.future);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, 32),
            children: [
              if (r.hasRole) ...[
                _Roles(roles: r),
                const SizedBox(height: 16),
                Text(
                  '🧪 ${l10n.curationQueue}',
                  style: LammaType.displaySm.copyWith(color: c.textPrimary),
                ),
                const SizedBox(height: 8),
                _Queue(roles: r),
                const SizedBox(height: 24),
              ],
              const _ApplyCard(),
            ],
          ),
        ),
      ),
    );
  }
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
    return GlowCard(
      glow: GlowLevel.soft,
      accent: c.correct,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (roles.isAdmin)
            Text('🛡️ Admin', style: LammaType.titleMd.copyWith(color: c.textPrimary)),
          if (roles.curatorOf.isNotEmpty)
            Text(
              '🌱 ${l10n.curatorOf}: ${roles.curatorOf.map((x) => name(x['subcategory'] as Map<String, dynamic>?)).join('، ')}',
              style: LammaType.bodyMd.copyWith(color: c.textSecondary),
            ),
          if (roles.editorOf.isNotEmpty)
            Text(
              '✍️ ${l10n.editorOf}: ${roles.editorOf.map((x) => name(x['category'] as Map<String, dynamic>?)).join('، ')}',
              style: LammaType.bodyMd.copyWith(color: c.textSecondary),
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
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(describeError(context, e)),
      data: (page) => page.items.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Column(
                children: [
                  const Mascot(size: 80, mood: MascotMood.sleepy),
                  Text(context.l10n.noData, style: LammaType.labelMd.copyWith(color: c.textMuted)),
                ],
              ),
            )
          : Column(
              children: [
                for (final (i, q) in page.items.indexed)
                  StaggerIn(
                    index: i,
                    child: _QueueRow(quiz: q, pickTypes: roles.pickTypes),
                  ),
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
    String label(String type) => switch (type) {
      'CURATOR' => '🌱 ${l10n.pickCurator}',
      'EDITOR' => '✍️ ${l10n.pickEditor}',
      _ => '⭐ ${l10n.pickFeatured}',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlowCard(
        onTap: () => context.push(Routes.quiz(q['id'] as String)),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(format.emoji, style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        q['title']?.toString() ?? '',
                        style: LammaType.titleMd.copyWith(color: c.textPrimary),
                      ),
                      Text(
                        '✍️ $author · ▶️ ${q['plays'] ?? 0} · $status',
                        style: LammaType.labelSm.copyWith(color: c.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if ((q['reviewNotes'] as String?)?.isNotEmpty ?? false) ...[
              const SizedBox(height: 6),
              Text(
                q['reviewNotes'] as String,
                style: LammaType.bodySm.copyWith(color: c.saffronText),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in widget.pickTypes)
                  ActionChip(
                    label: Text(label(t)),
                    onPressed: _busy == null ? () => _pick(t) : null,
                    avatar: _busy == t
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : null,
                  ),
              ],
            ),
          ],
        ),
      ),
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
            label: '${cat.icon ?? ''} ${cat.localized(arabic)} › ${s.localized(arabic)}',
          ),
    ];
    return GlowCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.applyCurator, style: LammaType.titleLg.copyWith(color: c.textPrimary)),
          const SizedBox(height: 10),
          DropdownMenu<String>(
            expandedInsets: EdgeInsets.zero,
            enableFilter: true,
            requestFocusOnTap: true,
            label: Text(l10n.categories),
            dropdownMenuEntries: options,
            onSelected: (v) => setState(() => _subcategoryId = v),
          ),
          const SizedBox(height: 10),
          LammaTextField(label: l10n.applyNote, controller: _note, maxLength: 500),
          const SizedBox(height: 10),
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
