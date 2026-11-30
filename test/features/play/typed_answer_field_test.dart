import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/play/inputs/typed_answer_field.dart';

import '../../helpers/pump_screen.dart';

void main() {
  testWidgets('a field that had the keyboard gets it back when the app returns', (tester) async {
    await pumpScreen(
      tester,
      Padding(
        padding: const EdgeInsets.all(16),
        child: TypedAnswerField(onText: (_) => null),
      ),
    );
    await tester.pump();
    bool focused() => tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;
    expect(focused(), isTrue);

    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    // The system takes the keyboard while the app is away.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(focused(), isFalse);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(focused(), isTrue);
  });
}
