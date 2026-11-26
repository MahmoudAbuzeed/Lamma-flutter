import 'dart:convert';
import 'dart:io';

import 'package:lamma/features/quiz/domain/mode.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

/// Loads a golden fixture and shapes it like `GET /quizzes/:id` would:
/// sanitized document plus salted answer keys.
/// [layout] overrides `settings.layout` (`paged` turns a CLASSIC fixture into questions).
QuizDetail fixtureDetail(
  String name, {
  String salt = 'test-salt',
  List<Mode>? modes,
  String? layout,
}) {
  final file = File('packages/lamma_contracts/contracts/fixtures/$name.json');
  final fx = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final doc = fx['doc'] as Map<String, dynamic>;
  if (layout != null) (doc['settings'] as Map<String, dynamic>)['layout'] = layout;
  final keys = computeAnswerKeys(doc, salt);
  final card = QuizCard.fromJson({
    'id': fx['id'],
    'title': fx['title'],
    'lang': fx['lang'],
    'format': fx['format'],
    'difficulty': fx['difficulty'],
    'publishedVersion': 1,
    'itemCount': (doc['items'] as List).length,
    'tags': ['fixture:$name'],
  });
  return QuizDetail(
    card: card,
    doc: QuizDocument.fromJson(sanitizeDocumentJson(doc)),
    answerKeys: keys,
    modes: modes ?? [officialMode('classic')],
  );
}

/// The full answers of a fixture, keyed by item id.
Map<String, Map<String, dynamic>> fixtureAnswers(String name) {
  final file = File('packages/lamma_contracts/contracts/fixtures/$name.json');
  final fx = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return {
    for (final i in (fx['doc'] as Map<String, dynamic>)['items'] as List)
      (i as Map)['id'] as String: Map<String, dynamic>.from(i),
  };
}

Mode officialMode(String slug, {Map<String, dynamic> rules = const {}}) => Mode(
  id: 'mode-$slug',
  slug: slug,
  name: slug,
  isOfficial: true,
  rules: switch (slug) {
    'minefield' => {
      'minefield': {'enabled': true, 'lives': 1},
      ...rules,
    },
    'sudden-death' => {
      'timer': {'kind': 'perItem', 'seconds': 10},
      'suddenDeath': true,
      ...rules,
    },
    'speed-run' => {
      'timer': {'kind': 'perItem', 'seconds': 5},
      'scoring': {
        'speed': {'minFraction': 0.2, 'exponent': 2},
      },
      ...rules,
    },
    'forced-order' => {'order': 'forced', ...rules},
    'wager-party' => {
      'timer': {'kind': 'perItem', 'seconds': 20},
      'wager': {'enabled': true, 'min': 100, 'max': 1000},
      ...rules,
    },
    _ => rules,
  },
);
