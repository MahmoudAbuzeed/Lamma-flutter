import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/media/media_url.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../media/data/media_repository.dart';
import '../../party_packs/domain/pack_question.dart';
import '../data/curation_repository.dart';

/// What the AI pre-review left for the admins: `pass`, `flag`, or null when
/// it did not run.
String? _verdictOf(Map<String, dynamic>? notes) {
  if (notes == null) return null;
  final verdict = notes['verdict'] ?? (notes['ai'] as Map<String, dynamic>?)?['verdict'];
  return verdict is String ? verdict : null;
}

String _authorOf(Map<String, dynamic> quiz) {
  final author = quiz['author'] as Map<String, dynamic>? ?? const {};
  final name = (author['name'] as String? ?? '').trim();
  final username = author['username'] as String?;
  if (name.isNotEmpty && username != null) return '$name · @$username';
  return name.isNotEmpty ? name : (username == null ? '' : '@$username');
}

/// Admins: the players' quizzes waiting for review, oldest first.
class ReviewQueueScreen extends ConsumerWidget {
  const ReviewQueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final queue = ref.watch(reviewQueueProvider);
    return LammaScaffold(
      accent: c.correct,
      appBar: LammaAppBar(title: l10n.reviewPacks),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(reviewQueueProvider.future),
        child: switch (queue) {
          AsyncData(:final value) when value.items.isEmpty => ListView(
            children: [EmptyState(mood: MascotMood.happy, title: l10n.reviewQueueEmpty)],
          ),
          AsyncData(:final value) => ListView.separated(
            padding: const EdgeInsets.all(LammaSpace.gutter),
            itemCount: value.items.length,
            separatorBuilder: (_, _) => const SizedBox(height: LammaSpace.sm),
            itemBuilder: (context, i) => _QueueRow(quiz: value.items[i]),
          ),
          AsyncError(:final error) => ListView(
            children: [EmptyState(title: describeError(context, error))],
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({required this.quiz});

  final Map<String, dynamic> quiz;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final verdict = _verdictOf(quiz['reviewNotes'] as Map<String, dynamic>?);
    final lang = quiz['lang'] as String? ?? 'ar';
    return GlowCard(
      onTap: () => context.push(Routes.reviewPack(quiz['id'] as String)),
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
      child: Row(
        children: [
          const LammaEmoji('📝', size: 36),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Text(
                    quiz['title'] as String? ?? '',
                    textDirection: AppLocale.directionFor(lang),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_authorOf(quiz)} · ${l10n.items((quiz['itemCount'] as num?)?.toInt() ?? 0)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: LammaType.labelMd.copyWith(color: c.textSecondary),
                ),
                if (verdict != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    verdict == 'pass' ? l10n.aiPass : l10n.aiFlag,
                    style: LammaType.labelSm.copyWith(
                      color: verdict == 'pass' ? c.correct : c.wrong,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Icon(LammaIcons.chevronEnd, color: c.textMuted),
        ],
      ),
    );
  }
}

/// Admins: one quiz waiting for review, every question with its answer, and
/// the decision.
class ReviewPackScreen extends ConsumerStatefulWidget {
  const ReviewPackScreen({required this.quizId, super.key});

  final String quizId;

  @override
  ConsumerState<ReviewPackScreen> createState() => _ReviewPackScreenState();
}

class _ReviewPackScreenState extends ConsumerState<ReviewPackScreen> {
  bool _busy = false;

  Future<void> _decide({required bool approve}) async {
    final l10n = context.l10n;
    String? reason;
    if (!approve) {
      reason = await _askReason();
      if (reason == null) return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(curationRepositoryProvider)
          .decide(widget.quizId, approve: approve, reason: reason);
      ref
        ..invalidate(reviewQueueProvider)
        ..invalidate(reviewItemProvider(widget.quizId));
      if (!mounted) return;
      showToast(context, approve ? l10n.packApproved : l10n.packDeclined);
      context.pop();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The reason the author reads; null when the admin backs out.
  Future<String?> _askReason() =>
      showDialog<String>(context: context, builder: (_) => const _ReasonDialog());

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final item = ref.watch(reviewItemProvider(widget.quizId));
    final waiting = item.value?['status'] == 'REVIEW';
    return LammaScaffold(
      accent: c.correct,
      appBar: LammaAppBar(title: item.value?['title'] as String? ?? l10n.reviewPacks),
      body: switch (item) {
        AsyncData(:final value) => _ReviewBody(quiz: value),
        AsyncError(:final error) => EmptyState(title: describeError(context, error)),
        _ => const Center(child: CircularProgressIndicator()),
      },
      bottom: waiting
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  LammaSpace.gutter,
                  LammaSpace.sm,
                  LammaSpace.gutter,
                  LammaSpace.sm,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: LammaButton(
                        label: l10n.declinePack,
                        kind: LammaButtonKind.secondary,
                        onPressed: _busy ? null : () => _decide(approve: false),
                      ),
                    ),
                    const SizedBox(width: LammaSpace.sm),
                    Expanded(
                      child: LammaButton(
                        label: l10n.approvePack,
                        onPressed: _busy ? null : () => _decide(approve: true),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}

/// Owns its text controller, which the closing animation still reads after
/// the dialog pops.
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog();

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.declinePack),
      content: TextField(
        controller: _reason,
        autofocus: true,
        maxLines: 3,
        maxLength: 300,
        decoration: InputDecoration(hintText: l10n.declineReasonHint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        TextButton(
          onPressed: () => Navigator.pop(context, _reason.text.trim()),
          child: Text(l10n.declinePack),
        ),
      ],
    );
  }
}

class _ReviewBody extends StatelessWidget {
  const _ReviewBody({required this.quiz});

  final Map<String, dynamic> quiz;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final lang = quiz['lang'] as String? ?? 'ar';
    final doc = quiz['doc'] as Map<String, dynamic>? ?? const {};
    final assetOf = <String, String>{
      for (final m in (doc['media'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
        if (m['id'] is String && m['assetId'] is String) m['id'] as String: m['assetId'] as String,
    };
    final items = (doc['items'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final notes = quiz['reviewNotes'] as Map<String, dynamic>?;
    final description = (quiz['description'] as String? ?? '').trim();
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        LammaSpace.gutter,
        LammaSpace.sm,
        LammaSpace.gutter,
        LammaSpace.xxl,
      ),
      children: [
        Text(_authorOf(quiz), style: LammaType.labelMd.copyWith(color: c.textSecondary)),
        if (description.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.xs),
          Text(
            description,
            textDirection: AppLocale.directionFor(lang),
            style: LammaType.bodyMd.copyWith(color: c.textPrimary),
          ),
        ],
        if (notes != null) ...[const SizedBox(height: LammaSpace.md), _AiNotes(notes: notes)],
        const SizedBox(height: LammaSpace.md),
        for (final (i, item) in items.indexed) ...[
          _QuestionCard(
            index: i + 1,
            item: item,
            question: PackQuestion.fromItem(item, assetOf),
            lang: lang,
          ),
          const SizedBox(height: LammaSpace.sm),
        ],
      ],
    );
  }
}

class _AiNotes extends StatelessWidget {
  const _AiNotes({required this.notes});

  final Map<String, dynamic> notes;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final verdict = _verdictOf(notes);
    final ai = notes['ai'] as Map<String, dynamic>?;
    final summary = ai?['summary'] as String?;
    final issues = (ai?['issues'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>();
    final duplicate = notes['duplicateOf'] as Map<String, dynamic>?;
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.aiNotes, style: LammaType.titleMd.copyWith(color: c.textPrimary)),
          if (verdict != null) ...[
            const SizedBox(height: LammaSpace.xs),
            Text(
              verdict == 'pass' ? l10n.aiPass : l10n.aiFlag,
              style: LammaType.labelMd.copyWith(color: verdict == 'pass' ? c.correct : c.wrong),
            ),
          ],
          if (duplicate != null)
            Text(
              l10n.aiDuplicateOf(duplicate['title'] as String? ?? ''),
              style: LammaType.bodySm.copyWith(color: c.wrong),
            ),
          if (summary != null && summary.isNotEmpty)
            Text(summary, style: LammaType.bodySm.copyWith(color: c.textSecondary)),
          for (final issue in issues)
            Text(
              '• ${[issue['itemId'], issue['kind'], issue['note']].whereType<String>().join(' · ')}',
              style: LammaType.bodySm.copyWith(color: c.textSecondary),
            ),
        ],
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.index,
    required this.item,
    required this.question,
    required this.lang,
  });

  final int index;
  final Map<String, dynamic> item;
  final PackQuestion? question;
  final String lang;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final q = question;
    final prompt = q?.text ?? ((item['prompt'] as Map<String, dynamic>?)?['text'] as String? ?? '');
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.md),
      child: Directionality(
        textDirection: AppLocale.directionFor(lang),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$index. $prompt', style: LammaType.titleMd.copyWith(color: c.textPrimary)),
            if (q?.assetId != null) ...[
              const SizedBox(height: LammaSpace.sm),
              _Picture(assetId: q!.assetId!),
            ],
            const SizedBox(height: LammaSpace.sm),
            if (q == null)
              const SizedBox.shrink()
            else if (!q.needsChoices) ...[
              for (final (i, option) in q.options.indexed)
                if (option.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '${i == q.correct ? '✓' : '•'} $option',
                      style: LammaType.bodyMd.copyWith(
                        color: i == q.correct ? c.correct : c.textSecondary,
                        fontWeight: i == q.correct ? FontWeight.w700 : null,
                      ),
                    ),
                  ),
            ] else ...[
              Text(
                '${l10n.answerIs}: ${q.answer}',
                style: LammaType.bodyMd.copyWith(color: c.correct, fontWeight: FontWeight.w700),
              ),
              if (q.aliases.isNotEmpty)
                Text(
                  '${l10n.alsoAccepted}: ${q.aliases}',
                  style: LammaType.bodySm.copyWith(color: c.textSecondary),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A question's picture, as the pack editor previews it.
class _Picture extends ConsumerStatefulWidget {
  const _Picture({required this.assetId});

  final String assetId;

  @override
  ConsumerState<_Picture> createState() => _PictureState();
}

class _PictureState extends ConsumerState<_Picture> {
  late final Future<String?> _url = _load();

  Future<String?> _load() async {
    final asset = await ref.read(mediaRepositoryProvider).get(widget.assetId);
    final variants = (asset['urls'] as Map<String, dynamic>?)?['variants'] as Map<String, dynamic>?;
    return resolveMediaUrl((variants?['800'] ?? variants?['thumb']) as String?);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: _url,
    builder: (context, snap) {
      final url = snap.data;
      return ClipRRect(
        borderRadius: BorderRadius.circular(LammaRadius.inner(LammaRadius.lg, LammaSpace.md)),
        child: AspectRatio(
          aspectRatio: 16 / 10,
          child: url == null
              ? ColoredBox(color: context.colors.surfaceRaised)
              : CachedNetworkImage(imageUrl: url, fit: BoxFit.cover),
        ),
      );
    },
  );
}
