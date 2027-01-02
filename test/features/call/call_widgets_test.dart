import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/call/presentation/call_widgets.dart';

import '../../helpers/call_count.dart';
import '../../helpers/pump_screen.dart';

class _Call extends CallController {
  _Call(this.initial);

  final CallState initial;
  final toggledMic = CallCount();

  @override
  CallState build(String roomId) => initial;

  void raise(CallNotice notice) =>
      state = state.copyWith(notice: notice, noticeSeq: state.noticeSeq + 1);

  void set(CallState next) => state = next;

  @override
  Future<void> toggleMic() async => toggledMic.add();

  @override
  Future<void> disconnect() async {}
}

const _inCall = CallState(
  status: CallStatus.connected,
  micOn: true,
  canPublish: true,
  videoAllowed: true,
  participants: [
    CallParticipant(identity: 'u1', name: 'Mona', isLocal: true, micOn: true),
    CallParticipant(identity: 'u2', name: 'Omar'),
  ],
);

Future<_Call> _pump(WidgetTester tester, CallState state, {bool callsOn = true}) async {
  final call = _Call(state);
  await pumpScreen(
    tester,
    const Column(
      children: [
        CallBar(roomId: 'r1'),
        VideoStrip(roomId: 'r1'),
      ],
    ),
    overrides: [
      callControllerProvider('r1').overrideWith(() => call),
      if (!callsOn) flagProvider(FlagKeys.voiceCalls).overrideWithValue(false),
    ],
  );
  return call;
}

void main() {
  testWidgets('out of the call there is one button; LiveKit off shows nothing', (tester) async {
    final call = await _pump(tester, const CallState());
    expect(find.text('Join voice'), findsOneWidget);
    expect(find.byTooltip('Mic'), findsNothing);

    call.set(const CallState(status: CallStatus.failed));
    await tester.pump();
    expect(find.text('Join voice'), findsOneWidget);
    expect(find.text("Couldn't join the call"), findsOneWidget);

    call.set(const CallState(status: CallStatus.unavailable));
    await tester.pump();
    expect(find.text('Join voice'), findsNothing);
  });

  testWidgets('a server with no calls offers no button to join one', (tester) async {
    await _pump(tester, const CallState(), callsOn: false);
    expect(find.text('Join voice'), findsNothing);
  });

  testWidgets('a tap that finds calls off says so once, then the bar goes', (tester) async {
    final call = await _pump(tester, const CallState());
    call
      ..set(const CallState(status: CallStatus.unavailable))
      ..raise(CallNotice.unavailable);
    await tester.pump();
    expect(find.text('Join voice'), findsNothing);
    expect(find.text("Voice calls aren't available yet"), findsOneWidget);
  });

  testWidgets('in the call: mic, camera when allowed, everyone in it, a way out', (tester) async {
    final call = await _pump(tester, _inCall);
    expect(find.byTooltip('Mic'), findsOneWidget);
    expect(find.byTooltip('Camera'), findsOneWidget);
    expect(find.byTooltip('Leave call'), findsOneWidget);
    expect(find.text('M'), findsOneWidget);
    expect(find.text('O'), findsOneWidget);

    await tester.tap(find.byTooltip('Mic'));
    expect(call.toggledMic.value, 1);

    // An audio-only room has no camera switch; a spectator's mic is not theirs to open.
    call.set(_inCall.copyWith(videoAllowed: false, canPublish: false, micOn: false));
    await tester.pump();
    expect(find.byTooltip('Camera'), findsNothing);
    await tester.tap(find.byTooltip('Mic'));
    expect(call.toggledMic.value, 1);
  });

  testWidgets('a reconnecting call keeps its controls and shows it is working', (tester) async {
    final call = await _pump(tester, _inCall);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    call.set(_inCall.copyWith(reconnecting: true));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byTooltip('Mic'), findsOneWidget);
  });

  testWidgets('the player is told what happened to their call', (tester) async {
    final call = await _pump(tester, _inCall);
    final said = <CallNotice, String>{
      CallNotice.micBlocked: 'mic',
      CallNotice.cameraBlocked: 'camera',
      CallNotice.removed: 'removed you from the call',
      CallNotice.dropped: 'The call dropped',
    };
    for (final MapEntry(key: notice, value: words) in said.entries) {
      call.raise(notice);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining(words), findsOneWidget, reason: '$notice');
    }
  });
}
