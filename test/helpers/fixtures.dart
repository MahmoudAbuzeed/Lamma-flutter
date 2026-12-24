import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/bank.dart';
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

/// [detail] as the server sends a topic: its document is one round dealt from a pool of
/// [total] questions, with [bank] saying where the player stands. [finished] is the topic
/// with no round left, which comes without a document.
QuizDetail asTopic(
  QuizDetail detail, {
  String? drawId = 'd1',
  int total = 320,
  int seen = 0,
  bool finished = false,
}) {
  final round = detail.doc?.items.length ?? 10;
  return QuizDetail(
    card: detail.card.copyWith(drawCount: round, itemCount: total),
    doc: finished ? null : detail.doc,
    answerKeys: finished ? null : detail.answerKeys,
    modes: detail.modes,
    myBest: detail.myBest,
    preload: detail.preload,
    bank: BankState(
      drawId: finished ? null : drawId,
      drawCount: round,
      total: total,
      seen: finished ? total : seen,
      roundsLeft: finished ? 0 : (total * 3 - seen) ~/ round,
      finished: finished,
    ),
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

Mode officialMode(
  String slug, {
  Map<String, dynamic> rules = const {},
  List<String> formats = const [],
}) => Mode(
  id: 'mode-$slug',
  slug: slug,
  name: slug,
  isOfficial: true,
  applicableFormats: formats,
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
    'party' => {
      'timer': {'kind': 'perItem', 'seconds': 30},
      'party': {'enabled': true},
      ...rules,
    },
    'teams' => {
      'timer': {'kind': 'perItem', 'seconds': 30},
      'team': {'enabled': true, 'answer': 'captain'},
      ...rules,
    },
    _ => rules,
  },
);

/// A server that knows [known] by slug and answers 404 for any other mode.
class FakeModes extends Fake implements ModesRepository {
  FakeModes(this.known);

  final List<Mode> known;
  final asked = <String>[];

  @override
  Future<Mode> get(String ref) async {
    asked.add(ref);
    return known.firstWhere(
      (m) => m.slug == ref || m.id == ref,
      orElse: () => throw const ApiHttpError(
        ErrorEnvelope(statusCode: 404, code: 'MODE_NOT_FOUND', message: ''),
      ),
    );
  }
}
