import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final vectors = readJson('vectors.json');
  final cases = (vectors['cases'] as List<dynamic>).cast<Map<String, dynamic>>();

  test('vectors file has the expected shape', () {
    expect(vectors['version'], 1);
    expect(cases, isNotEmpty);
  });

  for (final c in cases) {
    test('vector ${c['id']}', () {
      final opts = MatchOptions.fromJson(c['opts'] as Map<String, dynamic>?);
      final spec = AnswerSpec(
        canonical: c['canonical'] as String,
        aliases: (c['aliases'] as List<dynamic>? ?? const []).cast<String>(),
      );
      final result = matchTyped(c['input'] as String, spec, opts);
      expect(
        result.matched,
        c['expect'],
        reason: 'input=${c['input']} canonical=${c['canonical']} opts=${c['opts']}',
      );
    });
  }

  test('normalize is idempotent over every fixture answer', () {
    for (final fx in readFixtures()) {
      final doc = fx['doc'] as Map<String, dynamic>;
      final opts = MatchOptions.fromJson(
        (doc['settings'] as Map<String, dynamic>)['typedMatching'] as Map<String, dynamic>?,
      );
      for (final raw in doc['items'] as List<dynamic>) {
        final answer = (raw as Map<String, dynamic>)['answer'];
        if (answer is! Map<String, dynamic>) continue;
        for (final v in [
          answer['canonical'],
          ...(answer['aliases'] as List<dynamic>? ?? const []),
        ]) {
          final once = normalize(v as String, opts);
          expect(normalize(once, opts), once, reason: 'not idempotent for "$v"');
        }
      }
    }
  });

  test('normalize folds digits, diacritics, articles and punctuation', () {
    expect(normalize('القاهرة'), 'قاهره');
    expect(normalize('الـقـاهـرة'), 'قاهره');
    expect(normalize('مُحَمَّد'), 'محمد');
    expect(normalize('٢٠٢٤'), '2024');
    expect(normalize('۱۲۳'), '123');
    expect(normalize("Don't Stop"), 'dont stop');
    expect(normalize('The  Al-Ahly '), 'al ahly');
    expect(normalize('São Paulo'), 'sao paulo');
    expect(normalize('ال'), 'ال');
    expect(normalize('ألف'), 'الف');
    expect(normalize(''), '');
    expect(normalize('   '), '');
  });
}
