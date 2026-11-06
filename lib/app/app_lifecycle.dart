import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../core/providers/core_providers.dart';
import '../features/play/data/play_outbox.dart';

/// Flushes analytics on pause; re-pulls flags and resends queued plays on
/// resume. The play outbox also starts here so it sends at launch.
class AppLifecycle extends ConsumerStatefulWidget {
  const AppLifecycle({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppLifecycle> createState() => _AppLifecycleState();
}

class _AppLifecycleState extends ConsumerState<AppLifecycle> {
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onPause: () {
        final analytics = ref.read(analyticsProvider);
        analytics.flush();
        analytics.persist();
      },
      onResume: () {
        ref.read(featureFlagsControllerProvider.notifier).refresh();
        ref.read(playOutboxProvider.notifier).flush();
      },
    );
    ref.listenManual(playOutboxProvider, (_, _) {});
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
