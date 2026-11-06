import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Holds the app on the splash until its animation has played (or was skipped
/// for reduced motion), so a fast session restore never cuts the mark short.
class SplashGate extends Notifier<bool> {
  @override
  bool build() => false;

  void open() => state = true;
}

final splashGateProvider = NotifierProvider<SplashGate, bool>(SplashGate.new);
