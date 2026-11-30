import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/play/renderers/picture_box_grid.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';

class _Session extends PlaySession {
  _Session(this.preset);

  final PlaySessionState preset;

  @override
  PlaySessionState build(PlayArgs args) => preset;
}

void main() {
  testWidgets('a box opens its whole clue in a sheet', (tester) async {
    final detail = fixtureDetail('picturebox-1');
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await pumpScreen(
      tester,
      PictureBoxGrid(args: args),
      overrides: [
        playSessionProvider(args).overrideWith(
          () => _Session(
            PlaySessionState(
              status: PlayStatus.running,
              detail: detail,
              mode: detail.modes.first,
              items: detail.doc!.items,
            ),
          ),
        ),
      ],
    );
    await tester.pumpAndSettle();
    final clue = detail.doc!.items.first.prompt.text!;
    expect(find.text(clue), findsOneWidget);
    await tester.tap(find.text(clue));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(
      find.descendant(of: find.byType(BottomSheet), matching: find.text(clue)),
      findsOneWidget,
    );
  });
}
