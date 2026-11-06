import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/providers/core_providers.dart';
import '../../core/theme/device_tier.dart';

/// How much motion the user and the device can take.
enum MotionScale {
  full,
  reduced,
  off;

  bool get decor => this == MotionScale.full;
  bool get structure => this != MotionScale.off;
}

/// The user's reduce-motion setting (also honoured from the OS at runtime).
class ReduceMotionSetting extends Notifier<bool> {
  @override
  bool build() => ref.watch(prefsProvider).reduceMotion;

  Future<void> set(bool value) async {
    state = value;
    await ref.read(prefsProvider).setReduceMotion(value);
  }
}

final reduceMotionSettingProvider = NotifierProvider<ReduceMotionSetting, bool>(
  ReduceMotionSetting.new,
);

final motionScaleProvider = Provider<MotionScale>((ref) {
  final reduce = ref.watch(reduceMotionSettingProvider);
  final tier = ref.watch(deviceTierProvider);
  if (reduce) return MotionScale.reduced;
  if (tier == DeviceTier.low) return MotionScale.reduced;
  return MotionScale.full;
});

/// Pushes the resolved scale down the tree so widgets read it without a ref.
class MotionScope extends InheritedWidget {
  const MotionScope({required this.scale, required super.child, super.key});

  final MotionScale scale;

  static MotionScale of(BuildContext context) {
    final os = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final scope = context.dependOnInheritedWidgetOfExactType<MotionScope>();
    final scale = scope?.scale ?? MotionScale.full;
    if (os && scale == MotionScale.full) return MotionScale.reduced;
    return scale;
  }

  @override
  bool updateShouldNotify(MotionScope oldWidget) => oldWidget.scale != scale;
}

extension MotionContext on BuildContext {
  MotionScale get motion => MotionScope.of(this);
}
