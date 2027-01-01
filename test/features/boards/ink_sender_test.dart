import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/boards/data/ink_sender.dart';
import 'package:lamma/features/boards/domain/ink.dart';

InkLine piece(int id, List<int> points) => InkLine(id: id, color: 0, width: 0, points: points);

void main() {
  final sent = <Map<String, dynamic>>[];
  setUp(sent.clear);

  List<int> ids(Map<String, dynamic> op) => [
    for (final l in op['lines'] as List<dynamic>) (l as Map)['id'] as int,
  ];

  testWidgets('pieces of one line go together, and an undo keeps its place', (time) async {
    final s = InkSender((op) async {
      sent.add(op);
      return true;
    });
    s
      ..add(piece(1, [0, 0]))
      ..add(piece(1, [5, 5]))
      ..add(piece(2, [9, 9]))
      ..undo()
      ..add(piece(3, [1, 1]));
    await time.pump(const Duration(seconds: 1));
    expect(sent, hasLength(3));
    expect(ids(sent[0]), [1, 2]);
    expect(((sent[0]['lines'] as List).first as Map)['p'], [0, 0, 5, 5]);
    expect(sent[1], {'undo': true});
    expect(ids(sent[2]), [3]);
    s.close();
  });

  testWidgets('one op at a time: what is drawn meanwhile waits for the next', (time) async {
    final slow = Completer<bool?>();
    final s = InkSender((op) {
      sent.add(op);
      return sent.length == 1 ? slow.future : Future.value(true);
    })..add(piece(1, [0, 0]));
    await time.pump(const Duration(milliseconds: 200));
    s
      ..add(piece(1, [1, 1]))
      ..add(piece(1, [2, 2]));
    await time.pump(const Duration(seconds: 1));
    expect(sent, hasLength(1));
    slow.complete(true);
    await time.pump();
    await time.pump(const Duration(milliseconds: 200));
    expect(sent, hasLength(2));
    expect(((sent[1]['lines'] as List).single as Map)['p'], [1, 1, 2, 2]);
    s.close();
  });

  testWidgets('a long line is cut to what one op may hold', (time) async {
    final s = InkSender((op) async {
      sent.add(op);
      return true;
    })..add(piece(1, [for (var i = 0; i < 1000; i++) i]));
    await time.pump(const Duration(seconds: 1));
    final sizes = [
      for (final op in sent) (((op['lines'] as List).single as Map)['p'] as List).length,
    ];
    expect(sizes, [600, 400]);
    s.close();
  });

  testWidgets('a call that failed is sent again; a turn that is over takes no more', (time) async {
    final answers = <bool?>[false, true, null];
    final s = InkSender((op) async {
      sent.add(op);
      return answers.removeAt(0);
    })..add(piece(1, [0, 0]));
    await time.pump(const Duration(seconds: 2));
    expect(sent, hasLength(2));
    expect(sent[0], sent[1]);
    s.add(piece(2, [0, 0]));
    await time.pump(const Duration(seconds: 1));
    s.add(piece(3, [0, 0]));
    await time.pump(const Duration(seconds: 1));
    expect(sent, hasLength(3));
  });
}
