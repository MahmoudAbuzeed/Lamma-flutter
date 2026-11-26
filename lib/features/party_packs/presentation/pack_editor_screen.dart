import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/media/media_url.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../media/data/media_repository.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../rooms/presentation/party_options.dart';
import '../../studio/data/studio_repository.dart';
import '../domain/pack_question.dart';

/// Makes or edits a player's own question pack: a name, the language, and the
/// questions, each with a typed answer or choices and an optional picture.
/// Saved as a studio draft as you go; «خلّص» publishes it privately and pops
/// with its card, so the party it was opened from can use it at once.
class PackEditorScreen extends ConsumerStatefulWidget {
  const PackEditorScreen({super.key, this.quizId});

  final String? quizId;

  /// A party needs this many ready questions.
  static const int minQuestions = 5;

  @override
  ConsumerState<PackEditorScreen> createState() => _PackEditorScreenState();
}

class _PackEditorScreenState extends ConsumerState<PackEditorScreen> {
  final _title = TextEditingController();
  late String _lang = ref.read(localeControllerProvider).wire;
  final List<PackQuestion> _questions = [];
  List<Map<String, dynamic>> _keep = const [];
  List<Map<String, dynamic>> _keepMedia = const [];
  late String? _quizId = widget.quizId;
  String? _status;
  late bool _loading = widget.quizId != null;
  bool _dirty = false;
  bool _finishing = false;
  Timer? _autosave;
  Future<void>? _saving;
  int _seq = 0;

  /// The server keeps titles of 3 to 120 characters.
  static const int _minTitle = 3;

  @override
  void initState() {
    super.initState();
    _title.addListener(_markDirty);
    if (widget.quizId != null) {
      unawaited(_load());
    } else {
      _questions.add(_blank());
    }
  }

  @override
  void dispose() {
    _autosave?.cancel();
    _title.dispose();
    super.dispose();
  }

  PackQuestion _blank() =>
      PackQuestion(id: 'q${DateTime.now().millisecondsSinceEpoch % 100000}${_seq++}');

  Future<void> _load() async {
    try {
      final draft = await ref.read(studioRepositoryProvider).get(widget.quizId!);
      final parsed = packQuestions(draft.doc);
      if (!mounted) return;
      setState(() {
        _title.removeListener(_markDirty);
        _title.text = draft.card.title;
        _title.addListener(_markDirty);
        _lang = draft.card.lang;
        _status = draft.card.status;
        _questions
          ..clear()
          ..addAll(parsed.questions.isEmpty ? [_blank()] : parsed.questions);
        _keep = parsed.keep;
        _keepMedia = parsed.keepMedia;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showError(context, e);
    }
  }

  void _markDirty() {
    _dirty = true;
    _autosave?.cancel();
    _autosave = Timer(const Duration(milliseconds: 1500), () => unawaited(_save()));
  }

  /// One save at a time; a change made while saving is saved after it.
  Future<void> _save() async {
    if (_saving != null) await _saving;
    if (!_dirty) return;
    final run = _saveNow();
    _saving = run;
    try {
      await run;
    } finally {
      _saving = null;
    }
  }

  Future<void> _saveNow() async {
    final repo = ref.read(studioRepositoryProvider);
    final title = _title.text.trim();
    final ready = _questions.where((q) => q.complete).toList();
    if (_quizId == null && title.isEmpty && ready.isEmpty) return;
    _dirty = false;
    try {
      final id = _quizId ??= (await repo.create(
        title: title.length < _minTitle ? context.l10n.newQuestionPack : title,
        format: 'CLASSIC',
        lang: _lang,
      )).card.id;
      await repo.saveDraft(id, {
        if (title.length >= _minTitle) 'title': title,
        // A document needs at least one ready question; until then only the name is kept.
        if (ready.isNotEmpty || _keep.isNotEmpty)
          'doc': packDocument(_questions, keep: _keep, keepMedia: _keepMedia),
      });
      ref.invalidate(myDraftsProvider);
    } catch (e) {
      _dirty = true;
      if (mounted) showError(context, e);
    }
  }

  void _setLang(String lang) {
    setState(() => _lang = lang);
    final id = _quizId;
    if (id == null) return;
    unawaited(
      ref
          .read(studioRepositoryProvider)
          .saveDraft(id, {'lang': lang})
          .then<void>((_) => ref.invalidate(myDraftsProvider), onError: (_) {}),
    );
  }

  void _add() {
    setState(() => _questions.add(_blank()));
  }

  void _remove(PackQuestion q) {
    setState(() {
      _questions.remove(q);
      if (_questions.isEmpty) _questions.add(_blank());
    });
    _markDirty();
  }

  /// Pasted lines become questions: "question - answer", or a question with
  /// choices under it (the server's import parser).
  Future<void> _paste() async {
    final l10n = context.l10n;
    final text = await showDialog<String>(context: context, builder: (_) => const _PasteDialog());
    if (text == null || text.trim().isEmpty || !mounted) return;
    try {
      final parsed = await ref
          .read(studioRepositoryProvider)
          .parseImport(text, kind: text.contains(',') && text.contains('\n') ? 'csv' : 'paste');
      final items = (parsed['items'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
      if (items.isEmpty) {
        if (mounted) showToast(context, l10n.pasteNothingFound);
        return;
      }
      setState(() {
        _questions.removeWhere((q) => q.blank);
        for (final it in items) {
          final options = (it['options'] as List<dynamic>? ?? const []).cast<String>();
          final q = _blank()
            ..text = it['prompt']?.toString() ?? ''
            ..answer = it['answer']?.toString() ?? ''
            ..aliases = (it['aliases'] as List<dynamic>? ?? const []).join('، ');
          if (options.length >= PackQuestion.minOptions) {
            q
              ..choices = true
              ..options = options.take(PackQuestion.maxOptions).toList()
              ..correct = ((it['correctIndex'] as num?)?.toInt() ?? 0).clamp(0, options.length - 1);
          }
          _questions.add(q);
        }
      });
      _markDirty();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _finish() async {
    final l10n = context.l10n;
    final ready = _questions.where((q) => q.complete).length;
    if (_title.text.trim().length < _minTitle) {
      showToast(context, l10n.packNeedsName);
      return;
    }
    if (ready < PackEditorScreen.minQuestions) {
      showToast(context, l10n.packNeedsMore(PackEditorScreen.minQuestions));
      return;
    }
    if (!await ensureAccount(context, ref, AccountAction.publishQuiz)) return;
    setState(() => _finishing = true);
    try {
      _dirty = true;
      await _save();
      final id = _quizId;
      if (id == null) return;
      // A new pack is private; one already published keeps what it is.
      final firstTime = _status == null || _status == 'DRAFT';
      final card = await ref
          .read(studioRepositoryProvider)
          .publish(id, visibility: firstTime ? 'private' : null);
      ref.invalidate(myDraftsProvider);
      if (!mounted) return;
      showToast(context, l10n.packReady);
      context.pop(QuizCard.fromJson(card));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _finishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final ready = _questions.where((q) => q.complete).length;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _save();
        if (context.mounted) context.pop();
      },
      child: LammaScaffold(
        accent: c.coral,
        appBar: LammaAppBar(
          title: widget.quizId == null ? l10n.newQuestionPack : l10n.editPack,
          actions: [
            IconButton(
              tooltip: l10n.pasteQuestions,
              onPressed: _loading ? null : _paste,
              icon: const Icon(LammaIcons.paste),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(LammaSpace.gutter),
                children: [
                  LammaTextField(
                    label: l10n.packTitle,
                    hint: l10n.packTitleHint,
                    controller: _title,
                    maxLength: 120,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: LammaSpace.md),
                  PartyOption(
                    title: l10n.packLanguage,
                    child: PartySegments<String>(
                      values: const ['ar-EG', 'ar', 'en'],
                      selected: _lang,
                      label: (v) => switch (v) {
                        'ar' => l10n.languageAr,
                        'en' => l10n.languageEn,
                        _ => l10n.languageArEg,
                      },
                      onChanged: _setLang,
                    ),
                  ),
                  const SizedBox(height: LammaSpace.lg),
                  for (final (i, q) in _questions.indexed) ...[
                    _QuestionCard(
                      key: ValueKey(q.id),
                      index: i,
                      question: q,
                      direction: AppLocale.directionFor(_lang),
                      onChanged: () {
                        setState(() {});
                        _markDirty();
                      },
                      onRemove: () => _remove(q),
                    ),
                    const SizedBox(height: LammaSpace.md),
                  ],
                  LammaButton(
                    label: l10n.addQuestion,
                    icon: const Icon(LammaIcons.add),
                    kind: LammaButtonKind.secondary,
                    onPressed: _add,
                  ),
                  const SizedBox(height: LammaSpace.md),
                  Text(
                    _status == null || _status == 'DRAFT' || _status == 'PRIVATE'
                        ? l10n.packPrivateNote
                        : l10n.packPublicNote,
                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                  ),
                ],
              ),
        bottom: _loading
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    LammaSpace.gutter,
                    LammaSpace.sm,
                    LammaSpace.gutter,
                    LammaSpace.sm,
                  ),
                  child: LammaButton(
                    label: l10n.packDone(ready),
                    icon: const Icon(LammaIcons.check),
                    loading: _finishing,
                    onPressed: _finishing ? null : _finish,
                  ),
                ),
              ),
      ),
    );
  }
}

/// One question: what is asked, the picture with it, and how it is answered.
class _QuestionCard extends ConsumerStatefulWidget {
  const _QuestionCard({
    required this.index,
    required this.question,
    required this.direction,
    required this.onChanged,
    required this.onRemove,
    super.key,
  });

  final int index;
  final PackQuestion question;
  final TextDirection direction;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  ConsumerState<_QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends ConsumerState<_QuestionCard> {
  PackQuestion get _q => widget.question;
  late final _text = TextEditingController(text: _q.text);
  late final _answer = TextEditingController(text: _q.answer);
  late final _aliases = TextEditingController(text: _q.aliases);
  late final List<TextEditingController> _options = [
    for (final o in _q.options) TextEditingController(text: o),
  ];
  bool _uploading = false;
  Future<String?>? _preview;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => _set(() => _q.text = _text.text));
    _answer.addListener(() => _set(() => _q.answer = _answer.text));
    _aliases.addListener(() => _set(() => _q.aliases = _aliases.text));
    for (final (i, o) in _options.indexed) {
      o.addListener(() => _setOption(i, o.text));
    }
    if (_q.assetId != null) _preview = _thumbOf(_q.assetId!);
  }

  @override
  void dispose() {
    for (final c in [_text, _answer, _aliases, ..._options]) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(VoidCallback change) {
    change();
    widget.onChanged();
  }

  void _setOption(int i, String text) {
    if (i < _q.options.length) _set(() => _q.options[i] = text);
  }

  Future<String?> _thumbOf(String assetId) async {
    final asset = await ref.read(mediaRepositoryProvider).get(assetId);
    final variants = (asset['urls'] as Map<String, dynamic>?)?['variants'] as Map<String, dynamic>?;
    return resolveMediaUrl((variants?['thumb'] ?? variants?['800']) as String?);
  }

  Future<void> _pickPicture() async {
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
      final variants =
          (asset['urls'] as Map<String, dynamic>?)?['variants'] as Map<String, dynamic>?;
      setState(() {
        _preview = Future.value(
          resolveMediaUrl((variants?['thumb'] ?? variants?['800']) as String?),
        );
      });
      _set(() {
        _q
          ..assetId = assetId
          ..mediaId = 'p${_q.id}';
      });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _dropPicture() {
    setState(() => _preview = null);
    _set(() {
      _q
        ..assetId = null
        ..mediaId = null;
    });
  }

  void _addOption() {
    if (_q.options.length >= PackQuestion.maxOptions) return;
    setState(() {
      _q.options.add('');
      _bindOptions();
    });
  }

  void _removeOption(int i) {
    if (_q.options.length <= PackQuestion.minOptions) return;
    setState(() {
      _q.options.removeAt(i);
      if (_q.correct == i) {
        _q.correct = 0;
      } else if (_q.correct > i) {
        _q.correct -= 1;
      }
      _bindOptions();
    });
    widget.onChanged();
  }

  /// One controller per choice, each writing to its own row. The old ones go
  /// after this frame, once no field holds them.
  void _bindOptions() {
    final old = List.of(_options);
    _options
      ..clear()
      ..addAll([for (final o in _q.options) TextEditingController(text: o)]);
    for (final (i, o) in _options.indexed) {
      o.addListener(() => _setOption(i, o.text));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final o in old) {
        o.dispose();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    return GlowCard(
      child: Directionality(
        textDirection: widget.direction,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (_q.complete)
                  Icon(LammaIcons.checkCircle, size: LammaIconSize.sm, color: c.correct)
                else
                  Icon(LammaIcons.radioOff, size: LammaIconSize.sm, color: c.textMuted),
                const SizedBox(width: LammaSpace.xs),
                Expanded(
                  child: Text(
                    l10n.questionN(widget.index + 1),
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  ),
                ),
                IconButton(
                  tooltip: l10n.removeQuestion,
                  onPressed: widget.onRemove,
                  icon: Icon(LammaIcons.delete, color: c.textSecondary),
                ),
              ],
            ),
            LammaTextField(
              label: l10n.questionLabel,
              hint: l10n.questionHint,
              controller: _text,
              maxLength: 500,
              textDirection: widget.direction,
            ),
            const SizedBox(height: LammaSpace.sm),
            _PictureRow(
              preview: _preview,
              uploading: _uploading,
              onPick: _pickPicture,
              onRemove: _dropPicture,
            ),
            const SizedBox(height: LammaSpace.sm),
            PartySegments<bool>(
              values: const [false, true],
              selected: _q.choices,
              label: (choices) => choices ? l10n.useChoices : l10n.typedAnswer,
              onChanged: (v) => _set(() => setState(() => _q.choices = v)),
            ),
            const SizedBox(height: LammaSpace.sm),
            if (!_q.choices) ...[
              LammaTextField(
                label: l10n.answerLabel,
                controller: _answer,
                maxLength: 200,
                textDirection: widget.direction,
              ),
              const SizedBox(height: LammaSpace.xs),
              LammaTextField(
                label: l10n.otherSpellings,
                hint: l10n.otherSpellingsHint,
                controller: _aliases,
                textDirection: widget.direction,
              ),
            ] else ...[
              for (final (i, controller) in _options.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: LammaSpace.xs),
                  child: Row(
                    children: [
                      _RightChoice(
                        selected: _q.correct == i,
                        label: l10n.rightChoice,
                        onTap: () => _set(() => setState(() => _q.correct = i)),
                      ),
                      const SizedBox(width: LammaSpace.sm),
                      Expanded(
                        child: LammaTextField(
                          label: l10n.choiceN(i + 1),
                          controller: controller,
                          maxLength: 120,
                          textDirection: widget.direction,
                        ),
                      ),
                      if (_options.length > PackQuestion.minOptions)
                        IconButton(
                          tooltip: l10n.removeChoice,
                          onPressed: () => _removeOption(i),
                          icon: Icon(LammaIcons.close, color: c.textSecondary),
                        ),
                    ],
                  ),
                ),
              if (_options.length < PackQuestion.maxOptions)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: _addOption,
                    icon: const Icon(LammaIcons.add, size: LammaIconSize.sm),
                    label: Text(l10n.addChoice),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Marks the right choice: a ring that fills when chosen.
class _RightChoice extends StatelessWidget {
  const _RightChoice({required this.selected, required this.label, required this.onTap});

  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      selected: selected,
      child: Squishy(
        onTap: onTap,
        semanticLabel: label,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Icon(
              selected ? LammaIcons.checkCircle : LammaIcons.radioOff,
              color: selected ? c.correct : c.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _PictureRow extends StatelessWidget {
  const _PictureRow({
    required this.preview,
    required this.uploading,
    required this.onPick,
    required this.onRemove,
  });

  final Future<String?>? preview;
  final bool uploading;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    if (uploading) {
      return const Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    final picture = preview;
    if (picture == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: onPick,
          icon: const Icon(LammaIcons.imageAdd, size: LammaIconSize.sm),
          label: Text(l10n.addPhoto),
        ),
      );
    }
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(LammaRadius.sm),
          child: SizedBox.square(
            dimension: 64,
            child: FutureBuilder<String?>(
              future: picture,
              builder: (context, snap) {
                final url = snap.data;
                return url == null
                    ? ColoredBox(
                        color: c.surfaceRaised,
                        child: Icon(LammaIcons.image, color: c.textMuted),
                      )
                    : CachedNetworkImage(imageUrl: url, fit: BoxFit.cover);
              },
            ),
          ),
        ),
        const SizedBox(width: LammaSpace.sm),
        TextButton(onPressed: onRemove, child: Text(l10n.removePhoto)),
      ],
    );
  }
}

class _PasteDialog extends StatefulWidget {
  const _PasteDialog();

  @override
  State<_PasteDialog> createState() => _PasteDialogState();
}

class _PasteDialogState extends State<_PasteDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.pasteQuestions),
      content: TextField(
        controller: _text,
        autofocus: true,
        minLines: 5,
        maxLines: 10,
        decoration: InputDecoration(hintText: l10n.pasteQuestionsHint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        TextButton(
          onPressed: () => Navigator.pop(context, _text.text),
          child: Text(l10n.addQuestions),
        ),
      ],
    );
  }
}
