import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../core/providers/core_providers.dart';
import '../core/router/app_router.dart';
import '../features/auth/presentation/auth_upgrade.dart';
import '../features/community/data/community_repository.dart';
import '../features/discover/data/discover_repository.dart';
import '../features/moderation/data/pending_warnings.dart';
import '../features/monetization/data/subscription_repository.dart';
import '../features/play/data/play_outbox.dart';
import '../features/progress/data/progress_repository.dart';
import '../features/quiz/data/quiz_repository.dart';
import '../features/rooms/data/rooms_repository.dart';
import '../features/social/data/social_repository.dart';
import '../features/studio/data/studio_repository.dart';

/// Flushes analytics on pause; re-pulls flags and what the plan allows, and
/// resends queued plays on resume. The play outbox also starts here so it sends at launch, and a
/// change of the person signed in is handled here because it can happen on
/// any screen, with or without the tabs underneath.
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
        ref.invalidate(entitlementsProvider);
        ref.read(playOutboxProvider.notifier).flush();
        unawaited(ref.read(pendingWarningsProvider.notifier).refresh());
      },
    );
    ref.listenManual(playOutboxProvider, (_, _) {});
    // Keeps the warnings read and listened for from sign-in on.
    ref.listenManual(pendingWarningsProvider, (_, _) {});
    // The store follows the person signed in, and the plan follows the server.
    ref.listenManual(storeIdentityProvider, (_, _) {});
    ref.listenManual(planRefreshProvider, (_, _) {});
    ref.listenManual(premiumPacksRefreshProvider, (_, _) {});
    ref.listenManual(
      authControllerProvider.select((s) => (id: s.user?.id, guest: s.isGuest)),
      _onPersonChanged,
    );
  }

  void _onPersonChanged(({String? id, bool guest})? prev, ({String? id, bool guest}) next) {
    if (prev == null || next.id == null || prev == next) return;
    // Same screens, different person: anything cached for the guest is stale.
    ref
      ..invalidate(discoverFeedProvider)
      ..invalidate(favoriteIdsProvider)
      ..invalidate(myDraftsProvider)
      ..invalidate(myRoomsProvider);
    ref.read(progressVersionProvider.notifier).bump();
    ref.read(socialVersionProvider.notifier).bump();
    if (prev.guest && !next.guest) {
      // A guest signed in: close the sign-in screens over wherever they were.
      final router = ref.read(routerProvider);
      WidgetsBinding.instance.addPostFrameCallback((_) => finishAuthUpgrade(router));
    }
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
