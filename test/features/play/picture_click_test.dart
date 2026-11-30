import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/play/renderers/picture_click_board.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';

class _Session extends PlaySession {
  _Session(this.preset);

  final PlaySessionState preset;
  final taps = <String>[];

  @override
  PlaySessionState build(PlayArgs args) => preset;

  @override
  bool? answerRegion(String regionId) {
    taps.add(regionId);
    return true;
  }
}

void main() {
  testWidgets('opens framed on the hotspots, and a tap lands where it was aimed', (tester) async {
    final detail = fixtureDetail('pictureclick-1');
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    final session = _Session(
      PlaySessionState(
        status: PlayStatus.running,
        detail: detail,
        mode: detail.modes.first,
        items: detail.doc!.items,
      ),
    );
    await pumpScreen(
      tester,
      PictureClickBoard(args: args),
      overrides: [playSessionProvider(args).overrideWith(() => session)],
    );
    await tester.pumpAndSettle();
    final viewer = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
    expect(viewer.transformationController!.value.getMaxScaleOnAxis(), greaterThan(1));

    // r-tower: a 160 px square at (250, 400) of a 1200 x 800 picture.
    final picture = tester.renderObject<RenderBox>(
      find.descendant(of: find.byType(PictureClickBoard), matching: find.byType(CustomPaint)).last,
    );
    final scale = picture.size.width / 1200;
    await tester.tapAt(picture.localToGlobal(const Offset(330, 480) * scale));
    await tester.pump();
    expect(session.taps, ['r-tower']);
    // Past the tapped region's flash.
    await tester.pump(const Duration(seconds: 1));
  });
}
