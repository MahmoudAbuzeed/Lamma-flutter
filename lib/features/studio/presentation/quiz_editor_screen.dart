import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/recorder_sheet.dart';
import '../../../shared/widgets/widgets.dart';
import '../../media/data/media_repository.dart';
import '../../monetization/presentation/paywall.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../../quiz/presentation/format_label.dart';
import '../data/draft_cache.dart';
import '../data/studio_repository.dart';
import 'format_editors/grid_editor.dart';
import 'format_editors/map_editor.dart';
import 'format_editors/picture_click_editor.dart';
import 'studio_sheets.dart';
import 'studio_tab.dart' show quizStatusStyle;

/// Generic document editor: items with prompt, input and answer, per-format
/// extras (pool, buckets, order), autosave, imports, AI draft and publish.
/// GRID, MAP and PICTURE_CLICK keep their authoring for a later pass.
class QuizEditorScreen extends ConsumerStatefulWidget {
  const QuizEditorScreen({required this.quizId, super.key});

  final String quizId;

  @override
  ConsumerState<QuizEditorScreen> createState() => _QuizEditorScreenState();
}

class _QuizEditorScreenState extends ConsumerState<QuizEditorScreen> {
  StudioDraft? _draft;
  Map<String, dynamic>? _doc;
  Object? _error;
  Timer? _autosave;
  bool _dirty = false;
  bool _saving = false;
  bool _busy = false;
  String _title = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _autosave?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await ref.read(studioRepositoryProvider).get(widget.quizId);
      final userId = ref.read(authControllerProvider).user?.id;
      final unsynced = ref.read(draftCacheProvider).read(widget.quizId, userId: userId);
      if (!mounted) return;
      setState(() {
        _draft = d;
        _doc = _ensureDoc(unsynced == null ? d : StudioDraft(card: d.card, doc: unsynced.doc));
        _title = unsynced?.title.isNotEmpty ?? false ? unsynced!.title : d.card.title;
      });
      if (unsynced != null) {
        showToast(context, context.l10n.draftRestored);
        _markDirty();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Map<String, dynamic> _ensureDoc(StudioDraft d) {
    final doc = Map<String, dynamic>.from(d.doc);
    doc['version'] ??= 1;
    doc['format'] ??= d.card.format.wire;
    doc['settings'] ??= {
      'defaultInput': _defaultInput(d.card.format.wire),
      'allowedInputs': [_defaultInput(d.card.format.wire)],
    };
    doc['items'] ??= <dynamic>[];
    if (doc['format'] == 'CLICKABLE') doc['pool'] ??= <dynamic>[];
    if (doc['format'] == 'SORTABLE') doc['buckets'] ??= <dynamic>[];
    return doc;
  }

  static String _defaultInput(String format) => switch (format) {
    'MULTIPLE_CHOICE' => 'mcq',
    'CLICKABLE' || 'PICTURE_CLICK' || 'MAP' => 'tap_region',
    'ORDER_UP' => 'drag_order',
    'SORTABLE' => 'drag_bucket',
    _ => 'typed',
  };

  String get _format => _doc?['format'] as String? ?? 'CLASSIC';
  List<dynamic> get _items => (_doc?['items'] as List<dynamic>?) ?? const [];

  void _markDirty() {
    _dirty = true;
    _autosave?.cancel();
    _autosave = Timer(const Duration(milliseconds: 1500), _save);
    setState(() {});
  }

  Future<void> _save() async {
    if (!_dirty || _doc == null || _saving) return;
    setState(() => _saving = true);
    final cache = ref.read(draftCacheProvider);
    // Kept on the device until the server has it, so offline edits survive.
    await cache.write(
      widget.quizId,
      userId: ref.read(authControllerProvider).user?.id,
      doc: _doc!,
      title: _title,
    );
    try {
      final d = await ref.read(studioRepositoryProvider).saveDraft(widget.quizId, {
        'doc': _doc,
        'title': _title,
      });
      _dirty = false;
      await cache.remove(widget.quizId);
      if (mounted) setState(() => _draft = d);
    } on ApiNetworkError {
      // Offline: the device copy is restored and saved on the next open.
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _publish() async {
    await _save();
    if (!mounted || !await ensureAccount(context, ref, AccountAction.publishQuiz) || !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await ref.read(studioRepositoryProvider).publish(widget.quizId);
      ref.invalidate(myDraftsProvider);
      if (mounted) {
        showToast(context, quizStatusStyle(context, '${res['status'] ?? 'PUBLISHED'}').$2);
        await _load();
      }
    } on ApiHttpError catch (e) {
      if (mounted) {
        final errors = e.envelope.errors
            ?.map((x) => x is Map ? (x['message'] ?? x['path'] ?? x).toString() : x.toString())
            .join('\n');
        showToast(context, errors?.isNotEmpty ?? false ? errors! : e.message);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _aiDraft() async {
    if (!await ensureAccount(context, ref, AccountAction.aiDraft) || !mounted) return;
    final topic = await _prompt(context, emoji: '🤖', title: context.l10n.aiDraft, hint: 'topic');
    if (topic == null || topic.isEmpty) return;
    setState(() => _busy = true);
    try {
      final res = await ref
          .read(studioRepositoryProvider)
          .aiDraft(
            widget.quizId,
            topic: topic,
            count: 8,
            lang: ref.read(localeControllerProvider).wire,
          );
      setState(() {
        _doc = _ensureDoc(StudioDraft(card: _draft!.card, doc: res['doc'] as Map<String, dynamic>));
        _dirty = false;
      });
    } on ApiHttpError catch (e) {
      if (!mounted) return;
      // The day's drafts are used up: a plan that lifts the limit, if one is sold.
      if (await offerUpgrade(context, ref, e, source: PaywallSource.aiDraft) || !mounted) return;
      showToast(context, e.isProviderOff ? context.l10n.featureOff : e.message);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final text = await _prompt(
      context,
      emoji: '📋',
      title: context.l10n.importText,
      hint: 'question, answer\n…',
      multiline: true,
    );
    if (text == null || text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final repo = ref.read(studioRepositoryProvider);
      final parsed = await repo.parseImport(text, kind: text.contains(',') ? 'csv' : 'paste');
      final items = parsed['items'] as List<dynamic>? ?? const [];
      final doc = await repo.importDocument(
        items,
        format: _format == 'MULTIPLE_CHOICE' ? 'MULTIPLE_CHOICE' : 'CLASSIC',
      );
      _appendImported((doc['doc'] as Map<String, dynamic>?) ?? doc);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// AI vision reads a photo of a printed quiz into items (503 when AI is off).
  Future<void> _importPhoto() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 80,
    );
    if (picked == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await picked.readAsBytes();
      final repo = ref.read(studioRepositoryProvider);
      final items = await repo.importPhoto(
        imageBase64: base64Encode(bytes),
        mime: picked.mimeType ?? (picked.path.endsWith('.png') ? 'image/png' : 'image/jpeg'),
        lang: ref.read(localeControllerProvider).wire,
      );
      if (items.isEmpty) return;
      final doc = await repo.importDocument(
        items,
        format: _format == 'MULTIPLE_CHOICE' ? 'MULTIPLE_CHOICE' : 'CLASSIC',
      );
      _appendImported((doc['doc'] as Map<String, dynamic>?) ?? doc);
    } on ApiHttpError catch (e) {
      if (mounted) showToast(context, e.isProviderOff ? context.l10n.featureOff : e.message);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Dictated questions: speech to text on the server (503 when it is off).
  Future<void> _importVoice() async {
    final bytes = await showRecorderSheet(context, prompt: context.l10n.importVoiceHint);
    if (bytes == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final repo = ref.read(studioRepositoryProvider);
      final items = await repo.importVoice(
        audioBase64: base64Encode(bytes),
        mime: 'audio/wav',
        lang: ref.read(localeControllerProvider).wire,
      );
      if (items.isEmpty) return;
      final doc = await repo.importDocument(
        items,
        format: _format == 'MULTIPLE_CHOICE' ? 'MULTIPLE_CHOICE' : 'CLASSIC',
      );
      _appendImported((doc['doc'] as Map<String, dynamic>?) ?? doc);
    } on ApiHttpError catch (e) {
      if (mounted) showToast(context, e.isProviderOff ? context.l10n.featureOff : e.message);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Adds imported items after the existing ones instead of replacing the
  /// draft; ids are prefixed so they cannot collide with items already there.
  void _appendImported(Map<String, dynamic> imported) {
    final incoming = (imported['items'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    if (incoming.isEmpty) return;
    final current = _doc!['items'] as List<dynamic>;
    final stamp = DateTime.now().millisecondsSinceEpoch % 100000;
    setState(() {
      if (current.isEmpty) {
        _doc = _ensureDoc(StudioDraft(card: _draft!.card, doc: imported));
      } else {
        for (final (i, it) in incoming.indexed) {
          final id = 'm$stamp$i';
          final input = it['input'];
          if (input is Map<String, dynamic> && input['options'] is List) {
            final rename = <String, String>{};
            for (final o in (input['options'] as List<dynamic>).cast<Map<String, dynamic>>()) {
              final newId = '${id}o${rename.length}';
              rename[o['id'] as String] = newId;
              o['id'] = newId;
            }
            final correct = input['correctOptionId'];
            if (correct is String && rename[correct] != null) {
              input['correctOptionId'] = rename[correct];
            }
          }
          current.add({...it, 'id': id});
        }
      }
    });
    _markDirty();
  }

  Future<void> _openVersions() async {
    await _save();
    if (!mounted) return;
    final restored = await showVersionsSheet(context, widget.quizId);
    if (restored) await _load();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.deleteQuiz),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.l10n.ok)),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(studioRepositoryProvider).delete(widget.quizId);
      ref.invalidate(myDraftsProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _addItem() {
    final id = 'i${DateTime.now().millisecondsSinceEpoch % 100000}';
    final kind =
        (_doc!['settings'] as Map<String, dynamic>)['defaultInput'] as String? ??
        _defaultInput(_format);
    final item = <String, dynamic>{
      'id': id,
      'prompt': {'kind': 'text', 'text': ''},
      'input': {'kind': kind},
      if (kind == 'typed') 'answer': {'canonical': '', 'aliases': <String>[]},
      if (kind == 'mcq')
        'input': {
          'kind': 'mcq',
          'options': [
            for (var i = 0; i < 4; i++) {'id': '${id}o$i', 'text': ''},
          ],
          'correctOptionId': '${id}o0',
        },
      if (kind == 'true_false') 'input': {'kind': 'true_false', 'correct': true},
      if (_format == 'ORDER_UP') 'orderIndex': _items.length,
    };
    setState(() => (_doc!['items'] as List<dynamic>).add(item));
    _markDirty();
    _editItem(_items.length - 1);
  }

  Future<void> _editItem(int index) async {
    final item = Map<String, dynamic>.from(_items[index] as Map);
    final result = await showModalBottomSheet<Map<String, dynamic>?>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ItemSheet(item: item, doc: _doc!, quizId: widget.quizId),
    );
    if (result == null) return;
    setState(() {
      if (result['__delete'] == true) {
        (_doc!['items'] as List<dynamic>).removeAt(index);
      } else {
        (_doc!['items'] as List<dynamic>)[index] = result;
      }
      if (_format == 'ORDER_UP') _reindexOrder();
    });
    _markDirty();
  }

  void _reindexOrder() {
    for (final (i, it) in _items.indexed) {
      (it as Map<String, dynamic>)['orderIndex'] = i;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    if (_error != null) {
      return LammaScaffold(
        appBar: const LammaAppBar(),
        body: Center(child: Text(describeError(context, _error!))),
      );
    }
    final draft = _draft;
    if (draft == null || _doc == null) {
      return const LammaScaffold(body: Center(child: CircularProgressIndicator()));
    }
    final editable = const {
      'CLASSIC',
      'MULTIPLE_CHOICE',
      'SLIDESHOW',
      'PICTURE_BOX',
      'CLICKABLE',
      'ORDER_UP',
      'SORTABLE',
    }.contains(_format);
    final builtByEditor = const {'GRID', 'PICTURE_CLICK', 'MAP'}.contains(_format);
    final incomplete = _items.any((it) => itemProblem(it as Map<String, dynamic>, _format) != null);
    return PopScope(
      onPopInvokedWithResult: (_, _) => _save(),
      child: LammaScaffold(
        accent: c.lilac,
        appBar: LammaAppBar(
          titleWidget: Text(_title, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            if (_saving)
              const Padding(
                padding: EdgeInsets.all(14),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            PopupMenuButton<String>(
              onSelected: (v) => switch (v) {
                'ai' => _aiDraft(),
                'import' => _import(),
                'photo' => _importPhoto(),
                'voice' => _importVoice(),
                'versions' => _openVersions(),
                'collaborators' => showCollaboratorsSheet(context, widget.quizId),
                'analytics' => context.push(Routes.studioAnalytics(widget.quizId, title: _title)),
                'delete' => _delete(),
                'title' => _renameTitle(),
                _ => null,
              },
              itemBuilder: (_) => [
                _menuItem('title', LammaIcons.edit, l10n.rename),
                _menuItem('ai', LammaIcons.sparkle, l10n.aiDraft),
                _menuItem('import', LammaIcons.paste, l10n.importText),
                _menuItem('photo', LammaIcons.camera, l10n.importPhoto),
                _menuItem('voice', LammaIcons.mic, l10n.importVoice),
                const PopupMenuDivider(),
                _menuItem('versions', LammaIcons.history, l10n.versions),
                _menuItem('collaborators', LammaIcons.userAdd, l10n.collaborators),
                if (draft.card.publishedVersion != null)
                  _menuItem('analytics', LammaIcons.insights, l10n.analytics),
                const PopupMenuDivider(),
                _menuItem('delete', LammaIcons.delete, l10n.deleteQuiz, color: c.wrong),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            if (draft.reviewNotes != null && draft.reviewNotes!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  LammaSpace.gutter,
                  LammaSpace.xs,
                  LammaSpace.gutter,
                  0,
                ),
                child: GlowCard(
                  padding: const EdgeInsets.all(LammaSpace.md),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const LammaEmoji('📝', size: LammaIconSize.md),
                      const SizedBox(width: LammaSpace.sm),
                      Expanded(
                        child: Text(
                          draft.reviewNotes!,
                          style: LammaType.bodySm.copyWith(color: c.textPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (draft.problems.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  LammaSpace.gutter,
                  LammaSpace.sm,
                  LammaSpace.gutter,
                  0,
                ),
                child: GlowCard(
                  padding: const EdgeInsets.all(LammaSpace.md),
                  // Blended onto paper: the soft red is translucent and would show the shadow.
                  color: Color.alphaBlend(c.wrongSoft, c.surface),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final p in draft.problems.take(5))
                        Text('• $p', style: LammaType.labelMd.copyWith(color: c.wrong)),
                    ],
                  ),
                ),
              ),
            if (_format == 'GRID')
              Expanded(
                child: GridEditor(doc: _doc!, lang: draft.card.lang, onChanged: _markDirty),
              )
            else if (_format == 'PICTURE_CLICK')
              Expanded(
                child: PictureClickEditor(doc: _doc!, onChanged: _markDirty),
              )
            else if (_format == 'MAP')
              Expanded(
                child: MapEditor(doc: _doc!, lang: draft.card.lang, onChanged: _markDirty),
              )
            else if (!editable)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Mascot(size: 100, mood: MascotMood.thinking),
                      Text(
                        '$_format · ${l10n.comingSoon}',
                        style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
              )
            else if (_items.isEmpty)
              Expanded(
                child: EmptyState(
                  mood: MascotMood.thinking,
                  title: l10n.editorEmptyTitle,
                  body: l10n.editorEmptyBody,
                ),
              )
            else
              Expanded(
                child: ReorderableListView.builder(
                  padding: const EdgeInsets.all(LammaSpace.gutter),
                  itemCount: _items.length,
                  onReorderItem: (from, to) {
                    setState(() {
                      final list = _doc!['items'] as List<dynamic>;
                      final it = list.removeAt(from);
                      list.insert(to, it);
                      if (_format == 'ORDER_UP') _reindexOrder();
                    });
                    _markDirty();
                  },
                  itemBuilder: (context, i) {
                    final it = _items[i] as Map<String, dynamic>;
                    final prompt = (it['prompt'] as Map?)?['text']?.toString() ?? '';
                    final answer =
                        (it['answer'] as Map?)?['canonical']?.toString() ??
                        _optionText(it, (it['input'] as Map?)?['correctOptionId']?.toString());
                    final verdict = (it['input'] as Map?)?['correct'] as bool?;
                    final incomplete = itemProblem(it, _format) != null;
                    return Padding(
                      key: ValueKey(it['id']),
                      padding: const EdgeInsets.only(bottom: LammaSpace.sm),
                      child: StaggerIn(
                        index: i,
                        child: GlowCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: LammaSpace.md,
                            vertical: LammaSpace.sm + 2,
                          ),
                          onTap: () => _editItem(i),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 24,
                                child: Text(
                                  '${i + 1}',
                                  style: LammaType.statMd.copyWith(color: c.textMuted),
                                  textDirection: TextDirection.ltr,
                                ),
                              ),
                              const SizedBox(width: LammaSpace.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    EmojiText(
                                      prompt.isEmpty ? '…' : prompt,
                                      style: LammaType.titleMd.copyWith(color: c.textPrimary),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (answer != null)
                                      EmojiText(
                                        answer,
                                        style: LammaType.labelMd.copyWith(color: c.correct),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      )
                                    else if (verdict != null)
                                      Icon(
                                        verdict ? LammaIcons.checkCircle : LammaIcons.cancelCircle,
                                        size: LammaIconSize.sm,
                                        color: verdict ? c.correct : c.wrong,
                                      ),
                                  ],
                                ),
                              ),
                              if (incomplete) ...[
                                const SizedBox(width: LammaSpace.sm),
                                Icon(
                                  LammaIcons.warning,
                                  size: LammaIconSize.md,
                                  color: c.wrong,
                                  semanticLabel: l10n.editorIncomplete,
                                ),
                              ],
                              const SizedBox(width: LammaSpace.sm),
                              Icon(
                                LammaIcons.dragHandle,
                                size: LammaIconSize.md,
                                color: c.textMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            if (editable || builtByEditor)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  LammaSpace.gutter,
                  LammaSpace.xs,
                  LammaSpace.gutter,
                  LammaSpace.md,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (editable && incomplete)
                      Padding(
                        padding: const EdgeInsets.only(bottom: LammaSpace.sm),
                        child: Text(
                          l10n.editorIncomplete,
                          style: LammaType.labelMd.copyWith(color: c.wrong),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    if (_format == 'CLICKABLE' || _format == 'SORTABLE')
                      Padding(
                        padding: const EdgeInsets.only(bottom: LammaSpace.sm),
                        child: LammaButton(
                          label: _format == 'CLICKABLE'
                              ? l10n.editorChoicesList
                              : l10n.editorGroups,
                          icon: LammaEmoji(
                            _format == 'CLICKABLE' ? '🏷' : '🗂',
                            size: LammaIconSize.md,
                          ),
                          kind: LammaButtonKind.secondary,
                          size: LammaButtonSize.md,
                          onPressed: _editOptionsList,
                        ),
                      ),
                    Row(
                      children: [
                        if (editable) ...[
                          Expanded(
                            child: LammaButton(
                              label: l10n.addQuestion,
                              icon: const Icon(LammaIcons.add),
                              kind: LammaButtonKind.secondary,
                              size: LammaButtonSize.md,
                              onPressed: _addItem,
                            ),
                          ),
                          const SizedBox(width: LammaSpace.sm),
                        ],
                        Expanded(
                          child: LammaButton(
                            label: l10n.editorPublish,
                            icon: const LammaEmoji('🚀', size: LammaIconSize.md),
                            size: LammaButtonSize.md,
                            loading: _busy,
                            onPressed: _busy || _items.isEmpty || (editable && incomplete)
                                ? null
                                : _publish,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  String? _optionText(Map<String, dynamic> it, String? optionId) {
    if (optionId == null) return null;
    for (final o in ((it['input'] as Map?)?['options'] as List<dynamic>? ?? const [])) {
      if ((o as Map)['id'] == optionId) return o['text']?.toString();
    }
    return null;
  }

  Future<void> _renameTitle() async {
    final t = await _prompt(context, emoji: '✏', title: context.l10n.rename, initial: _title);
    if (t == null || t.trim().isEmpty) return;
    setState(() => _title = t.trim());
    _markDirty();
  }

  /// Pool (CLICKABLE) or buckets (SORTABLE): one option per line.
  Future<void> _editOptionsList() async {
    final key = _format == 'CLICKABLE' ? 'pool' : 'buckets';
    final current = (_doc![key] as List<dynamic>? ?? const [])
        .map((o) => (o as Map)['text']?.toString() ?? '')
        .join('\n');
    final text = await _prompt(
      context,
      emoji: key == 'pool' ? '🏷' : '🗂',
      initial: current,
      multiline: true,
    );
    if (text == null) return;
    final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    setState(() {
      _doc![key] = [
        for (final (i, l) in lines.indexed) {'id': '${key[0]}$i', 'text': l},
      ];
    });
    _markDirty();
  }
}

/// A one-field dialog. [emoji] heads it; [title] names it where the wording exists.
Future<String?> _prompt(
  BuildContext context, {
  required String emoji,
  String? title,
  String? hint,
  String? initial,
  bool multiline = false,
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          LammaEmoji(emoji, size: LammaIconSize.xl),
          if (title != null) ...[
            const SizedBox(width: LammaSpace.sm),
            Expanded(child: Text(title)),
          ],
        ],
      ),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLines: multiline ? 8 : 1,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.l10n.cancel)),
        TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(ctx.l10n.ok)),
      ],
    ),
  );
}

/// A field with a picture at its start.
class _ArtField extends StatelessWidget {
  const _ArtField({
    required this.emoji,
    required this.controller,
    required this.label,
    this.hint,
    this.autofocus = false,
    this.onSubmitted,
    this.maxLines = 1,
  });

  final String emoji;
  final TextEditingController controller;
  final String label;
  final String? hint;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;
  final int maxLines;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    autofocus: autofocus,
    onFieldSubmitted: onSubmitted,
    minLines: 1,
    maxLines: maxLines,
    style: LammaType.bodyLg.copyWith(color: context.colors.textPrimary),
    decoration: InputDecoration(prefixIcon: _FieldArt(emoji), labelText: label, hintText: hint),
  );
}

/// The picture at the start of a field.
class _FieldArt extends StatelessWidget {
  const _FieldArt(this.emoji);

  final String emoji;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(LammaSpace.md),
    child: LammaEmoji(emoji, size: LammaIconSize.lg),
  );
}

/// One item: prompt (text / image / emoji), input kind, answer, hint, options.
class _ItemSheet extends ConsumerStatefulWidget {
  const _ItemSheet({required this.item, required this.doc, required this.quizId});

  final Map<String, dynamic> item;
  final Map<String, dynamic> doc;
  final String quizId;

  @override
  ConsumerState<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends ConsumerState<_ItemSheet> {
  late final Map<String, dynamic> _item =
      jsonDecode(jsonEncode(widget.item)) as Map<String, dynamic>;
  late final _prompt = TextEditingController(
    text: (_item['prompt'] as Map)['text']?.toString() ?? '',
  );
  late final _answer = TextEditingController(
    text: (_item['answer'] as Map?)?['canonical']?.toString() ?? '',
  );
  late final _hint = TextEditingController(text: _item['hint']?.toString() ?? '');
  late final _explanation = TextEditingController(text: _item['explanation']?.toString() ?? '');
  List<Map<String, dynamic>> _suggestions = const [];
  bool _uploading = false;

  /// What Save found missing; cleared by the next Save that passes.
  ItemProblem? _error;

  String get _format => widget.doc['format'] as String;
  Map<String, dynamic> get _input => _item['input'] as Map<String, dynamic>;
  String get _kind => _input['kind'] as String;

  @override
  void dispose() {
    _prompt.dispose();
    _answer.dispose();
    _hint.dispose();
    _explanation.dispose();
    super.dispose();
  }

  void _setKind(String kind) {
    setState(() {
      final id = _item['id'];
      _item['input'] = switch (kind) {
        'mcq' => {
          'kind': 'mcq',
          'options': [
            for (var i = 0; i < 4; i++) {'id': '${id}o$i', 'text': ''},
          ],
          'correctOptionId': '${id}o0',
        },
        'true_false' => {'kind': 'true_false', 'correct': true},
        'slider' => {
          'kind': 'slider',
          'range': {'min': 0, 'max': 100, 'step': 1},
          'correctValue': 50,
          'tolerance': {'pct': 5},
        },
        'emoji' => {
          'kind': 'emoji',
          'emojiOptions': ['😀', '😢', '😡', '😱'],
          'correctEmoji': '😀',
        },
        _ => {'kind': kind},
      };
      if (kind == 'typed') {
        _item['answer'] ??= {'canonical': '', 'aliases': <String>[]};
      } else {
        _item.remove('answer');
      }
    });
  }

  Future<void> _suggestAliases() async {
    final canonical = _answer.text.trim();
    if (canonical.isEmpty) return;
    try {
      final s = await ref
          .read(studioRepositoryProvider)
          .aliasSuggestions(
            canonical: canonical,
            aliases: _aliases,
            lang: widget.doc['lang'] as String?,
          );
      setState(() => _suggestions = s);
    } catch (_) {}
  }

  List<String> get _aliases =>
      ((_item['answer'] as Map?)?['aliases'] as List<dynamic>? ?? const []).cast<String>();

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null) return;
    setState(() => _uploading = true);
    try {
      final bytes = await picked.readAsBytes();
      final mime = picked.mimeType ?? (picked.path.endsWith('.png') ? 'image/png' : 'image/jpeg');
      final asset = await ref
          .read(mediaRepositoryProvider)
          .upload(bytes: bytes, mime: mime, kind: 'IMAGE');
      final assetId = asset['id'] as String? ?? asset['assetId'] as String;
      final mediaId = 'm${DateTime.now().millisecondsSinceEpoch % 100000}';
      final media = (widget.doc['media'] as List<dynamic>?) ?? (widget.doc['media'] = <dynamic>[]);
      media.add({'id': mediaId, 'assetId': assetId, 'kind': 'image'});
      setState(() {
        if (_format == 'SLIDESHOW' || _format == 'PICTURE_BOX') {
          _item['mediaId'] = mediaId;
        } else {
          _item['prompt'] = {'kind': 'image', 'mediaId': mediaId, 'text': _prompt.text};
        }
      });
      unawaited(_suggestFromImage(assetId));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// Prefills empty fields from the image (never saves on its own). Silent
  /// when the AI is off or the asset was rejected.
  Future<void> _suggestFromImage(String assetId) async {
    try {
      final s = await ref
          .read(studioRepositoryProvider)
          .imageSuggest(assetId, lang: widget.doc['lang'] as String?);
      if (!mounted) return;
      var applied = false;
      setState(() {
        final prompt = s['prompt']?.toString() ?? '';
        if (_prompt.text.trim().isEmpty && prompt.isNotEmpty) {
          _prompt.text = prompt;
          applied = true;
        }
        final answer = s['answer']?.toString() ?? '';
        if (_kind == 'typed' && _answer.text.trim().isEmpty && answer.isNotEmpty) {
          _answer.text = answer;
          final aliases = (s['aliases'] as List<dynamic>? ?? const []).map((e) => '$e');
          _item['answer'] = {
            'canonical': answer,
            'aliases': {..._aliases, ...aliases}.where((a) => a != answer).toList(),
          };
          applied = true;
        }
      });
      if (applied) showToast(context, context.l10n.suggestionApplied);
    } catch (_) {
      // AI off (503) or not allowed: the creator fills the fields by hand.
    }
  }

  Map<String, dynamic> _collect() {
    _item['prompt'] = {...(_item['prompt'] as Map<String, dynamic>), 'text': _prompt.text.trim()};
    if (_kind == 'typed') {
      _item['answer'] = {
        'canonical': _answer.text.trim(),
        'aliases': _aliases,
        if ((_item['answer'] as Map?)?['display'] != null)
          'display': (_item['answer'] as Map)['display'],
      };
    }
    if (_hint.text.trim().isEmpty) {
      _item.remove('hint');
    } else {
      _item['hint'] = _hint.text.trim();
    }
    if (_explanation.text.trim().isEmpty) {
      _item.remove('explanation');
    } else {
      _item['explanation'] = _explanation.text.trim();
    }
    return _item;
  }

  void _save() {
    final item = _collect();
    final problem = itemProblem(item, _format);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    Navigator.pop(context, item);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final kinds = switch (_format) {
      'CLASSIC' || 'SLIDESHOW' => ['typed', 'mcq', 'true_false', 'slider', 'emoji'],
      'MULTIPLE_CHOICE' => ['mcq', 'true_false', 'emoji', 'slider'],
      'PICTURE_BOX' => ['typed', 'mcq'],
      _ => [_kind],
    };
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: EdgeInsets.fromLTRB(
          LammaSpace.gutter,
          LammaSpace.sm,
          LammaSpace.gutter,
          LammaSpace.xl + MediaQuery.viewInsetsOf(context).bottom,
        ),
        children: [
          Row(
            children: [
              Expanded(
                child: _ArtField(
                  emoji: '❓',
                  controller: _prompt,
                  autofocus: true,
                  label: l10n.editorQuestion,
                  hint: l10n.editorQuestionHint,
                  maxLines: 3,
                ),
              ),
              const SizedBox(width: LammaSpace.sm),
              IconButton.filledTonal(
                tooltip: l10n.editorAddImage,
                onPressed: _uploading ? null : _pickImage,
                icon: _uploading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LammaIcons.image),
              ),
            ],
          ),
          if ((_item['prompt'] as Map)['mediaId'] != null || _item['mediaId'] != null)
            Padding(
              padding: const EdgeInsets.only(top: LammaSpace.xs),
              child: Row(
                children: [
                  Icon(LammaIcons.image, size: LammaIconSize.xs, color: c.textMuted),
                  const SizedBox(width: LammaSpace.xs),
                  Expanded(
                    child: Text(
                      l10n.editorImageAdded,
                      style: LammaType.labelSm.copyWith(color: c.textMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: LammaSpace.md),
          if (kinds.length > 1) ...[
            Text(l10n.editorAnswerType, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
            const SizedBox(height: LammaSpace.xs),
            Wrap(
              spacing: LammaSpace.sm,
              runSpacing: LammaSpace.sm,
              children: [
                for (final k in kinds)
                  ChoiceChip(
                    label: Text(_kindLabel(l10n, k)),
                    selected: _kind == k,
                    onSelected: (_) => _setKind(k),
                  ),
              ],
            ),
          ],
          const SizedBox(height: LammaSpace.md),
          if (_kind == 'typed') ...[
            _ArtField(
              emoji: '✅',
              controller: _answer,
              label: l10n.editorAnswer,
              onSubmitted: (_) => _suggestAliases(),
            ),
            const SizedBox(height: LammaSpace.sm),
            Wrap(
              spacing: LammaSpace.sm,
              runSpacing: LammaSpace.sm,
              children: [
                for (final a in _aliases)
                  InputChip(
                    label: Text(a),
                    onDeleted: () => setState(
                      () => (_item['answer'] as Map<String, dynamic>)['aliases'] = _aliases
                          .where((x) => x != a)
                          .toList(),
                    ),
                  ),
                for (final s in _suggestions)
                  if (!_aliases.contains(s['alias'] ?? s['text']))
                    ActionChip(
                      avatar: const Icon(LammaIcons.add, size: LammaIconSize.sm),
                      label: Text((s['alias'] ?? s['text']).toString()),
                      onPressed: () => setState(
                        () => (_item['answer'] as Map<String, dynamic>)['aliases'] = [
                          ..._aliases,
                          (s['alias'] ?? s['text']).toString(),
                        ],
                      ),
                    ),
                ActionChip(
                  avatar: const Icon(LammaIcons.sparkle, size: LammaIconSize.sm),
                  label: Text(l10n.editorSuggestSpellings),
                  onPressed: _suggestAliases,
                ),
              ],
            ),
          ],
          if (_kind == 'mcq') ...[
            Text(l10n.editorPickCorrect, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
            const SizedBox(height: LammaSpace.xs),
            RadioGroup<String>(
              groupValue: _input['correctOptionId'] as String?,
              onChanged: (v) => setState(() => _input['correctOptionId'] = v),
              child: Column(
                children: [
                  for (final (i, o)
                      in (_input['options'] as List<dynamic>).cast<Map<String, dynamic>>().indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: LammaSpace.sm),
                      child: Row(
                        children: [
                          Radio<String>(value: o['id'] as String),
                          Expanded(
                            child: TextFormField(
                              initialValue: o['text']?.toString() ?? '',
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: l10n.editorOption(i + 1),
                              ),
                              onChanged: (v) => o['text'] = v,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (_kind == 'true_false')
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: LammaEmoji('✅', size: LammaIconSize.md)),
                ButtonSegment(value: false, label: LammaEmoji('❌', size: LammaIconSize.md)),
              ],
              showSelectedIcon: false,
              selected: {_input['correct'] == true},
              onSelectionChanged: (s) => setState(() => _input['correct'] = s.first),
            ),
          if (_kind == 'slider')
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: '${(_input['range'] as Map)['min']}',
                    decoration: InputDecoration(labelText: l10n.editorSliderMin, isDense: true),
                    keyboardType: TextInputType.number,
                    inputFormatters: const [AsciiDigitsFormatter()],
                    onChanged: (v) => (_input['range'] as Map)['min'] = num.tryParse(v) ?? 0,
                  ),
                ),
                const SizedBox(width: LammaSpace.sm),
                Expanded(
                  child: TextFormField(
                    initialValue: '${(_input['range'] as Map)['max']}',
                    decoration: InputDecoration(labelText: l10n.editorSliderMax, isDense: true),
                    keyboardType: TextInputType.number,
                    inputFormatters: const [AsciiDigitsFormatter()],
                    onChanged: (v) => (_input['range'] as Map)['max'] = num.tryParse(v) ?? 100,
                  ),
                ),
                const SizedBox(width: LammaSpace.sm),
                Expanded(
                  child: TextFormField(
                    initialValue: '${_input['correctValue']}',
                    decoration: InputDecoration(labelText: l10n.editorSliderAnswer, isDense: true),
                    keyboardType: TextInputType.number,
                    inputFormatters: const [AsciiDigitsFormatter()],
                    onChanged: (v) => _input['correctValue'] = num.tryParse(v) ?? 0,
                  ),
                ),
              ],
            ),
          if (_kind == 'emoji')
            Wrap(
              spacing: LammaSpace.sm,
              runSpacing: LammaSpace.sm,
              children: [
                for (final e in (_input['emojiOptions'] as List<dynamic>).cast<String>())
                  ChoiceChip(
                    label: LammaEmoji(e, size: LammaIconSize.lg),
                    showCheckmark: false,
                    selected: _input['correctEmoji'] == e,
                    onSelected: (_) => setState(() => _input['correctEmoji'] = e),
                  ),
              ],
            ),
          if (_format == 'CLICKABLE')
            DropdownButtonFormField<String>(
              initialValue: _item['poolOptionId'] as String?,
              decoration: const InputDecoration(prefixIcon: _FieldArt('🏷')),
              items: [
                for (final o in (widget.doc['pool'] as List<dynamic>? ?? const []))
                  DropdownMenuItem(
                    value: (o as Map)['id'] as String,
                    child: Text(o['text']?.toString() ?? ''),
                  ),
              ],
              onChanged: (v) => setState(() => _item['poolOptionId'] = v),
            ),
          if (_format == 'SORTABLE')
            DropdownButtonFormField<String>(
              initialValue: _item['bucketId'] as String?,
              decoration: const InputDecoration(prefixIcon: _FieldArt('🗂')),
              items: [
                for (final o in (widget.doc['buckets'] as List<dynamic>? ?? const []))
                  DropdownMenuItem(
                    value: (o as Map)['id'] as String,
                    child: Text(o['text']?.toString() ?? ''),
                  ),
              ],
              onChanged: (v) => setState(() => _item['bucketId'] = v),
            ),
          const SizedBox(height: LammaSpace.md),
          _ArtField(emoji: '💡', controller: _hint, label: l10n.editorHint),
          const SizedBox(height: LammaSpace.sm),
          _ArtField(
            emoji: '📖',
            controller: _explanation,
            label: l10n.editorExplanation,
            maxLines: 3,
          ),
          const SizedBox(height: LammaSpace.md),
          Wrap(
            spacing: LammaSpace.sm,
            runSpacing: LammaSpace.sm,
            children: [
              for (final d in Difficulty.values)
                ChoiceChip(
                  avatar: LevelMark(
                    d.mark,
                    color: context.colors.difficulty(d.wire),
                    size: LammaIconSize.sm,
                  ),
                  label: Text(d.label(l10n)),
                  showCheckmark: false,
                  selected: _item['difficulty'] == d.wire,
                  onSelected: (on) => setState(
                    () => on ? _item['difficulty'] = d.wire : _item.remove('difficulty'),
                  ),
                ),
            ],
          ),
          const SizedBox(height: LammaSpace.lg),
          if (_error case final problem?) ...[
            Row(
              children: [
                Icon(LammaIcons.warning, size: LammaIconSize.sm, color: c.wrong),
                const SizedBox(width: LammaSpace.xs),
                Expanded(
                  child: Text(
                    problem.label(l10n),
                    style: LammaType.labelLg.copyWith(color: c.wrong),
                  ),
                ),
              ],
            ),
            const SizedBox(height: LammaSpace.sm),
          ],
          Row(
            children: [
              LammaButton(
                label: MaterialLocalizations.of(context).deleteButtonTooltip,
                icon: const Icon(LammaIcons.delete),
                kind: LammaButtonKind.danger,
                expand: false,
                size: LammaButtonSize.md,
                onPressed: () => Navigator.pop(context, {'__delete': true}),
              ),
              const SizedBox(width: LammaSpace.sm),
              Expanded(
                child: LammaButton(label: l10n.save, size: LammaButtonSize.md, onPressed: _save),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

PopupMenuItem<String> _menuItem(String value, IconData icon, String label, {Color? color}) =>
    PopupMenuItem(
      value: value,
      child: ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: color),
        title: Text(label, style: color == null ? null : TextStyle(color: color)),
      ),
    );

String _kindLabel(L10n l10n, String kind) => switch (kind) {
  'typed' => l10n.editorKindTyped,
  'mcq' => l10n.editorKindMcq,
  'true_false' => l10n.editorKindTrueFalse,
  'slider' => l10n.editorKindSlider,
  'emoji' => l10n.editorKindEmoji,
  _ => kind,
};

/// The first thing a question still lacks before it can be played.
enum ItemProblem {
  question,
  answer,
  options,
  slider;

  String label(L10n l10n) => switch (this) {
    ItemProblem.question => l10n.editorErrQuestion,
    ItemProblem.answer => l10n.editorErrAnswer,
    ItemProblem.options => l10n.editorErrOptions,
    ItemProblem.slider => l10n.editorErrSlider,
  };
}

/// Null when [item] of a [format] quiz has what a player needs: a question
/// (words or a picture) and a right answer for its input.
@visibleForTesting
ItemProblem? itemProblem(Map<String, dynamic> item, String format) {
  bool filled(Object? v) {
    final t = v?.toString().trim() ?? '';
    return t.isNotEmpty && t != '…';
  }

  final prompt = item['prompt'] as Map?;
  final hasPicture = prompt?['mediaId'] != null || item['mediaId'] != null;
  if (!filled(prompt?['text']) && !hasPicture && prompt?['emoji'] == null) {
    return ItemProblem.question;
  }
  if (format == 'CLICKABLE' && item['poolOptionId'] == null) return ItemProblem.answer;
  if (format == 'SORTABLE' && item['bucketId'] == null) return ItemProblem.answer;
  final input = item['input'] as Map?;
  switch (input?['kind']) {
    case 'typed':
      if (!filled((item['answer'] as Map?)?['canonical'])) return ItemProblem.answer;
    case 'mcq':
      final options = (input!['options'] as List<dynamic>? ?? const [])
          .cast<Map<dynamic, dynamic>>();
      if (options.length < 2 || options.any((o) => !filled(o['text']) && o['mediaId'] == null)) {
        return ItemProblem.options;
      }
      if (!options.any((o) => o['id'] == input['correctOptionId'])) return ItemProblem.answer;
    case 'slider':
      final range = input!['range'] as Map?;
      final min = range?['min'] as num?;
      final max = range?['max'] as num?;
      final value = input['correctValue'] as num?;
      if (min == null || max == null || value == null || min >= max || value < min || value > max) {
        return ItemProblem.slider;
      }
  }
  return null;
}
