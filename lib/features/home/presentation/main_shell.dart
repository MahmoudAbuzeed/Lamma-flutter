import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/presentation/auth_upgrade.dart';
import '../../community/data/community_repository.dart';
import '../../discover/data/discover_repository.dart';
import '../../progress/data/progress_repository.dart';
import '../../rooms/data/pending_invites.dart';
import '../../rooms/data/rooms_repository.dart';
import '../../social/data/social_repository.dart';
import '../../studio/data/studio_repository.dart';

/// Bottom tabs, one job each: Home (play now) · Discover (browse) · Together
/// (play with people) · Studio (create) · Me (progress, library, account).
/// Together and Studio hide with their flags. Together wears the count of
/// fresh room invites, Me the count of incoming friend requests.
class MainShell extends ConsumerStatefulWidget {
  const MainShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  static const _tabScreens = [Routes.home, Routes.discover, Routes.live, Routes.studio, Routes.me];

  StatefulNavigationShell get shell => widget.shell;

  @override
  void initState() {
    super.initState();
    _reportTab();
  }

  @override
  void didUpdateWidget(MainShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Covers the bottom bar and cross-links like the streak chip alike.
    if (oldWidget.shell.currentIndex != shell.currentIndex) _reportTab();
  }

  void _reportTab() => ref.read(analyticsProvider).screenView(_tabScreens[shell.currentIndex]);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    ref.listen(authControllerProvider.select((s) => (id: s.user?.id, guest: s.isGuest)), (
      prev,
      next,
    ) {
      if (prev == null || next.id == null || prev == next) return;
      // Same tabs, different person: anything cached for the guest is stale.
      ref
        ..invalidate(discoverFeedProvider)
        ..invalidate(favoriteIdsProvider)
        ..invalidate(myDraftsProvider)
        ..invalidate(myRoomsProvider);
      ref.read(progressVersionProvider.notifier).bump();
      ref.read(socialVersionProvider.notifier).bump();
      if (prev.guest && !next.guest) {
        final router = GoRouter.of(context);
        WidgetsBinding.instance.addPostFrameCallback((_) => finishAuthUpgrade(router));
      }
    });
    final studioOn = ref.watch(flagProvider(FlagKeys.studio));
    final roomsOn =
        ref.watch(flagProvider(FlagKeys.rooms)) || ref.watch(flagProvider(FlagKeys.showdown));
    final isGuest = ref.watch(authControllerProvider.select((s) => s.isGuest));
    ref.watch(pendingInvitesProvider);
    final invites = roomsOn ? ref.read(pendingInvitesProvider.notifier).fresh.length : 0;
    final requests = isGuest
        ? 0
        : ref.watch(friendRequestsProvider.select((r) => r.value?.incoming.length ?? 0));
    final tabs = <(int, LammaNavItem)>[
      (
        0,
        LammaNavItem(label: l10n.tabHome, icon: LammaIcons.home, activeIcon: LammaIcons.homeActive),
      ),
      (
        1,
        LammaNavItem(
          label: l10n.tabDiscover,
          icon: LammaIcons.discover,
          activeIcon: LammaIcons.discoverActive,
        ),
      ),
      if (roomsOn)
        (
          2,
          LammaNavItem(
            label: l10n.tabLive,
            icon: LammaIcons.together,
            activeIcon: LammaIcons.togetherActive,
            badge: invites,
          ),
        ),
      if (studioOn)
        (
          3,
          LammaNavItem(
            label: l10n.tabStudio,
            icon: LammaIcons.studio,
            activeIcon: LammaIcons.studioActive,
          ),
        ),
      (
        4,
        LammaNavItem(
          label: l10n.tabMe,
          icon: LammaIcons.me,
          activeIcon: LammaIcons.meActive,
          badge: requests,
        ),
      ),
    ];
    final current = tabs.indexWhere((t) => t.$1 == shell.currentIndex).clamp(0, tabs.length - 1);
    return LammaBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        body: StatusBarScrim(child: BottomBarScrim(child: shell)),
        bottomNavigationBar: LammaNavBar(
          items: [for (final (_, item) in tabs) item],
          selectedIndex: current,
          onSelect: (i) {
            ref.read(hapticsProvider).tap();
            final branch = tabs[i].$1;
            shell.goBranch(branch, initialLocation: branch == shell.currentIndex);
          },
        ),
      ),
    );
  }
}
