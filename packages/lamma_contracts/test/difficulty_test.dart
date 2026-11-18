import 'dart:math' as math;

import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:test/test.dart';

import 'helpers.dart';

dynamic _dig(Map<String, dynamic> json, String path) {
  dynamic cur = json;
  for (final key in path.split('.')) {
    cur = (cur as Map)[key];
  }
  return cur;
}

void main() {
  final vectors = readJson('difficulty-vectors.json');
  final cases = (vectors['cases'] as List).cast<Map<String, dynamic>>();

  test('the vectors cover every official mode at every level plus edge cases', () {
    expect(cases.length, greaterThanOrEqualTo(36));
    expect(cases.map((c) => c['level']).toSet(), {'EASY', 'MEDIUM', 'HARD'});
  });

  for (final c in cases) {
    test('vector ${c['id']}', () {
      final rules = ModeRules.fromJson(c['rules'] as Map<String, dynamic>?);
      final level = DifficultyLevel.tryParse(c['level'] as String)!;
      final effective = applyDifficulty(rules, level);
      final out = effective.toJson();
      for (final e in (c['expect'] as Map<String, dynamic>).entries) {
        expect(_dig(out, e.key), e.value, reason: '${c['id']}: ${e.key}');
      }
      // No enabled flag moves, so the combination rules keep their verdict.
      for (final formats in [
        const ['CLASSIC'],
        const ['CLICKABLE'],
      ]) {
        expect(effective.validateCombination(formats), rules.validateCombination(formats));
      }
    });
  }

  test('MEDIUM is the identity', () {
    for (final c in cases) {
      final rules = ModeRules.fromJson(c['rules'] as Map<String, dynamic>?);
      expect(applyDifficulty(rules, DifficultyLevel.medium).toJson(), rules.toJson());
    }
  });

  test('scaleSeconds rounds like Math.round and respects the floors and caps', () {
    expect(scaleSeconds(300, DifficultyLevel.easy), 450);
    expect(scaleSeconds(5, DifficultyLevel.easy, kind: TimerKind.perItem), 8);
    expect(scaleSeconds(5, DifficultyLevel.hard, kind: TimerKind.perItem), 4);
    expect(scaleSeconds(3, DifficultyLevel.hard, kind: TimerKind.perItem), 3);
    expect(scaleSeconds(40, DifficultyLevel.hard), 30);
    expect(scaleSeconds(3000, DifficultyLevel.easy), 3600);
    expect(scaleSeconds(300, DifficultyLevel.medium), 300);
  });

  test('levels and choices parse, resolve and map from content tags', () {
    expect(DifficultyLevel.tryParse('HARD'), DifficultyLevel.hard);
    expect(DifficultyLevel.tryParse('EXPERT'), isNull);
    expect(DifficultyLevel.fromContent(Difficulty.expert), DifficultyLevel.hard);
    expect(DifficultyLevel.hard.contentWires, ['HARD', 'EXPERT']);
    expect(DifficultyLevel.easy.contentWires, ['EASY']);
    expect(PlayDifficulty.tryParse('RANDOM'), PlayDifficulty.random);
    expect(PlayDifficulty.hard.level, DifficultyLevel.hard);
    expect(PlayDifficulty.random.level, isNull);
    expect(PlayDifficulty.easy.resolve(math.Random(1)), DifficultyLevel.easy);
    final drawn = {for (var i = 0; i < 50; i++) PlayDifficulty.random.resolve(math.Random(i))};
    expect(drawn, DifficultyLevel.values.toSet());
    expect(PlayDifficulty.random.wire, 'RANDOM');
  });
}
