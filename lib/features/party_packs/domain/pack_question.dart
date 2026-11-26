/// One question of a player's own pack, as the pack editor holds it. A pack is
/// a CLASSIC quiz whose items are typed answers or choices, so a party plays
/// every one of them in full.
class PackQuestion {
  PackQuestion({
    required this.id,
    this.text = '',
    this.answer = '',
    this.aliases = '',
    this.choices = false,
    List<String>? options,
    this.correct = 0,
    this.mediaId,
    this.assetId,
  }) : options = options ?? ['', ''];

  final String id;
  String text;
  String answer;

  /// Other ways to write the answer, separated by commas.
  String aliases;

  /// Choices instead of a typed answer.
  bool choices;
  List<String> options;
  int correct;

  /// The picture with the question: its id in the document and its asset.
  String? mediaId;
  String? assetId;

  static const int minOptions = 2;
  static const int maxOptions = 4;

  List<String> get aliasList => aliases
      .split(RegExp('[,،]'))
      .map((a) => a.trim())
      .where((a) => a.isNotEmpty && a != answer.trim())
      .toSet()
      .toList();

  List<String> get filledOptions => [
    for (final o in options)
      if (o.trim().isNotEmpty) o.trim(),
  ];

  /// Something to ask and a way to be right: ready to play.
  bool get complete {
    final asks = text.trim().isNotEmpty || assetId != null;
    if (!asks) return false;
    if (!choices) return answer.trim().isNotEmpty;
    return filledOptions.length >= minOptions &&
        correct < options.length &&
        options[correct].trim().isNotEmpty;
  }

  /// Nothing typed yet.
  bool get blank =>
      text.trim().isEmpty &&
      answer.trim().isEmpty &&
      assetId == null &&
      options.every((o) => o.trim().isEmpty);

  /// The quiz-document item (contracts/schemas/quiz-document.schema.json).
  Map<String, dynamic> toItem() {
    final prompt = <String, dynamic>{
      'kind': assetId != null ? 'image' : 'text',
      if (text.trim().isNotEmpty) 'text': text.trim(),
      'mediaId': ?(assetId != null ? mediaId : null),
    };
    if (choices) {
      final kept = <Map<String, String>>[];
      String? correctId;
      for (final (i, o) in options.indexed) {
        if (o.trim().isEmpty) continue;
        final optionId = '${id}o$i';
        kept.add({'id': optionId, 'text': o.trim()});
        if (i == correct) correctId = optionId;
      }
      return {
        'id': id,
        'prompt': prompt,
        'input': {'kind': 'mcq', 'options': kept, 'correctOptionId': correctId},
      };
    }
    return {
      'id': id,
      'prompt': prompt,
      'input': {'kind': 'typed'},
      'answer': {'canonical': answer.trim(), 'aliases': aliasList},
    };
  }

  /// The editor's row for a document item; null for an item the editor does
  /// not make (it is kept as it is).
  static PackQuestion? fromItem(Map<String, dynamic> item, Map<String, String> assetOf) {
    final id = item['id'] as String?;
    final prompt = item['prompt'] as Map<String, dynamic>? ?? const {};
    final input = item['input'] as Map<String, dynamic>? ?? const {};
    if (id == null) return null;
    final mediaId = prompt['mediaId'] as String?;
    final base = PackQuestion(
      id: id,
      text: prompt['text'] as String? ?? '',
      mediaId: mediaId,
      assetId: mediaId == null ? null : assetOf[mediaId],
    );
    switch (input['kind']) {
      case 'typed':
        final answer = item['answer'] as Map<String, dynamic>? ?? const {};
        return base
          ..answer = answer['canonical'] as String? ?? ''
          ..aliases = (answer['aliases'] as List<dynamic>? ?? const []).join('، ');
      case 'mcq':
        final options = (input['options'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
        final index = options.indexWhere((o) => o['id'] == input['correctOptionId']);
        return base
          ..choices = true
          ..options = [for (final o in options) o['text'] as String? ?? '']
          ..correct = index < 0 ? 0 : index;
    }
    return null;
  }
}

/// A pack as a CLASSIC document: the ready questions, their pictures, and any
/// item the editor does not make, kept unchanged.
Map<String, dynamic> packDocument(
  List<PackQuestion> questions, {
  List<Map<String, dynamic>> keep = const [],
  List<Map<String, dynamic>> keepMedia = const [],
}) {
  final ready = questions.where((q) => q.complete).toList();
  final media = <Map<String, dynamic>>[
    ...keepMedia,
    for (final q in ready)
      if (q.assetId != null) {'id': q.mediaId, 'assetId': q.assetId, 'kind': 'image'},
  ];
  return {
    'version': 1,
    'format': 'CLASSIC',
    'settings': {
      'defaultInput': 'typed',
      'allowedInputs': ['typed', 'mcq'],
      'layout': 'paged',
    },
    'media': ?(media.isEmpty ? null : media),
    'items': [...ready.map((q) => q.toItem()), ...keep],
  };
}

/// The editor's rows for a saved pack, plus what it keeps untouched.
({
  List<PackQuestion> questions,
  List<Map<String, dynamic>> keep,
  List<Map<String, dynamic>> keepMedia,
})
packQuestions(Map<String, dynamic> doc) {
  final media = (doc['media'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
  final assetOf = {for (final m in media) m['id'] as String: m['assetId'] as String};
  final questions = <PackQuestion>[];
  final keep = <Map<String, dynamic>>[];
  for (final item in (doc['items'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) {
    final q = PackQuestion.fromItem(item, assetOf);
    q == null ? keep.add(item) : questions.add(q);
  }
  final used = {for (final q in questions) ?q.mediaId};
  return (
    questions: questions,
    keep: keep,
    keepMedia: [
      for (final m in media)
        if (!used.contains(m['id'])) m,
    ],
  );
}
