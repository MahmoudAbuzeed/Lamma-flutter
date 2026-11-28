import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/features/curation/data/curation_repository.dart';
import 'package:lamma/features/curation/presentation/pack_review_screens.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';

class _Curation extends Mock implements CurationRepository;

const _author = {'id': 'u9', 'name': 'Nour', 'username': 'nor94', 'trustLevel': 0};

final _waiting = <String, dynamic>{
  'id': 'q1',
  'title': 'Family night',
  'lang': 'en',
  'status': 'REVIEW',
  'itemCount': 2,
  'author': _author,
  'reviewNotes': {
    'verdict': 'flag',
    'ai': {
      'verdict': 'flag',
      'summary': 'One answer looks wrong',
      'issues': [
        {'itemId': 'i2', 'kind': 'factual', 'note': 'Canberra, not Sydney'},
      ],
    },
  },
  'doc': {
    'items': [
      {
        'id': 'i1',
        'prompt': {'kind': 'text', 'text': 'Capital of Egypt?'},
        'input': {'kind': 'typed'},
        'answer': {
          'canonical': 'Cairo',
          'aliases': ['Al Qahira'],
        },
      },
      {
        'id': 'i2',
        'prompt': {'kind': 'text', 'text': 'Capital of Australia?'},
        'input': {
          'kind': 'mcq',
          'options': [
            {'id': 'a', 'text': 'Sydney'},
            {'id': 'b', 'text': 'Canberra'},
          ],
          'correctOptionId': 'a',
        },
      },
    ],
    'media': <Object>[],
  },
};

void main() {
  late _Curation repo;

  setUp(() {
    repo = _Curation();
    when(() => repo.reviewQueue()).thenAnswer((_) async => Paged(items: [_waiting]));
    when(() => repo.reviewItem('q1')).thenAnswer((_) async => _waiting);
    when(
      () => repo.decide(
        any(),
        approve: any(named: 'approve'),
        reason: any(named: 'reason'),
      ),
    ).thenAnswer((_) async {});
  });

  List<Object> overrides() => [curationRepositoryProvider.overrideWithValue(repo)];

  testWidgets('the queue shows who made each pack, its size and the AI verdict', (tester) async {
    final nav = await pumpScreen(tester, const ReviewQueueScreen(), overrides: overrides());
    await settle(tester);
    expect(find.text('Family night'), findsOneWidget);
    expect(find.textContaining('Nour · @nor94'), findsOneWidget);
    expect(find.textContaining('2 questions'), findsOneWidget);
    expect(find.text('The AI has concerns'), findsOneWidget);
    await tester.tap(find.text('Family night'));
    await settle(tester);
    expect(nav, contains('/admin/review/q1'));
  });

  testWidgets('an admin reads every question with its answer and approves', (tester) async {
    await pumpScreen(tester, const ReviewPackScreen(quizId: 'q1'), overrides: overrides());
    await settle(tester);
    expect(find.text('1. Capital of Egypt?'), findsOneWidget);
    expect(find.text('Answer: Cairo'), findsOneWidget);
    expect(find.text('Also accepted: Al Qahira'), findsOneWidget);
    expect(find.text('✓ Sydney'), findsOneWidget);
    expect(find.text('• Canberra'), findsOneWidget);
    expect(find.text('One answer looks wrong'), findsOneWidget);
    expect(find.textContaining('Canberra, not Sydney'), findsOneWidget);

    await tester.tap(find.text('Approve'));
    await settle(tester);
    verify(() => repo.decide('q1', approve: true)).called(1);
  });

  testWidgets('declining asks for the reason the author will read', (tester) async {
    await pumpScreen(tester, const ReviewPackScreen(quizId: 'q1'), overrides: overrides());
    await settle(tester);
    await tester.tap(find.text('Decline'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Canberra is the capital');
    await tester.tap(find.widgetWithText(TextButton, 'Decline'));
    await settle(tester);
    verify(() => repo.decide('q1', approve: false, reason: 'Canberra is the capital')).called(1);
  });

  testWidgets('backing out of the reason decides nothing', (tester) async {
    await pumpScreen(tester, const ReviewPackScreen(quizId: 'q1'), overrides: overrides());
    await settle(tester);
    await tester.tap(find.text('Decline'));
    await settle(tester);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    verifyNever(
      () => repo.decide(
        any(),
        approve: any(named: 'approve'),
        reason: any(named: 'reason'),
      ),
    );
  });
}
