import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Render budget of the device. Low drops glows to borders, halves particle
/// counts and swaps shimmer for an opacity pulse.
enum DeviceTier { high, low }

/// The default is high because the first target is iOS; a "performance
/// mode" setting or a frame-time probe can lower it.
class DeviceTierSetting extends Notifier<DeviceTier> {
  @override
  DeviceTier build() => DeviceTier.high;

  void set(DeviceTier tier) => state = tier;
}

final deviceTierProvider = NotifierProvider<DeviceTierSetting, DeviceTier>(DeviceTierSetting.new);
