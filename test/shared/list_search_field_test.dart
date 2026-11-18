import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../helpers/pump_screen.dart';

void main() {
  testWidgets('ListSearchField waits for two characters and a pause, clears at once', (
    tester,
  ) async {
    final queries = <String>[];
    await pumpScreen(tester, ListSearchField(onQuery: queries.add, hint: 'Find'));
    final field = find.byType(TextField);

    await tester.enterText(field, 'a');
    await tester.pump(const Duration(milliseconds: 400));
    expect(queries, isEmpty, reason: 'one character is not a query');

    await tester.enterText(field, 'ab');
    await tester.pump(const Duration(milliseconds: 100));
    expect(queries, isEmpty, reason: 'still inside the debounce window');

    await tester.enterText(field, 'abc');
    await tester.pump(const Duration(milliseconds: 300));
    expect(queries, ['abc'], reason: 'only the settled text is sent');

    await tester.enterText(field, '');
    await tester.pump();
    expect(queries, ['abc', ''], reason: 'clearing is immediate');

    await tester.enterText(field, '  abc ');
    await tester.pump(const Duration(milliseconds: 300));
    expect(queries, ['abc', '', 'abc'], reason: 'trimmed');
  });
}
