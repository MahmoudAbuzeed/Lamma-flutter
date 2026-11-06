import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/providers/core_providers.dart';

part 'haptics_service.g.dart';

/// Haptic vocabulary. Timer heartbeats have their own switch.
class HapticsService {
  HapticsService({required this.enabled, required this.heartbeatEnabled});

  final bool Function() enabled;
  final bool Function() heartbeatEnabled;

  void tap() => _run(HapticFeedback.selectionClick);
  void light() => _run(HapticFeedback.lightImpact);
  void correct() => _run(HapticFeedback.mediumImpact);
  void wrong() => _run(HapticFeedback.heavyImpact);
  void heavy() => _run(HapticFeedback.heavyImpact);

  Future<void> streak() async {
    if (!enabled()) return;
    for (var i = 0; i < 3; i++) {
      await HapticFeedback.lightImpact();
      await Future<void>.delayed(const Duration(milliseconds: 70));
    }
  }

  void heartbeat() {
    if (!heartbeatEnabled()) return;
    _run(HapticFeedback.lightImpact);
  }

  void _run(Future<void> Function() f) {
    if (!enabled()) return;
    f();
  }
}

@Riverpod(keepAlive: true)
HapticsService haptics(Ref ref) => HapticsService(
  enabled: () => ref.read(hapticsEnabledProvider),
  heartbeatEnabled: () => ref.read(hapticsEnabledProvider) && ref.read(timerHeartbeatProvider),
);

@Riverpod(keepAlive: true)
class HapticsEnabled extends _$HapticsEnabled {
  @override
  bool build() => ref.watch(prefsProvider).haptics;

  Future<void> set(bool v) async {
    state = v;
    await ref.read(prefsProvider).setHaptics(v);
  }
}

@Riverpod(keepAlive: true)
class TimerHeartbeat extends _$TimerHeartbeat {
  @override
  bool build() => ref.watch(prefsProvider).timerHeartbeat;

  Future<void> set(bool v) async {
    state = v;
    await ref.read(prefsProvider).setTimerHeartbeat(v);
  }
}
