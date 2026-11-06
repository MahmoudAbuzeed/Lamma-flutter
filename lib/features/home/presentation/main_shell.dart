import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/presentation/auth_upgrade.dart';
import '../../community/data/community_repository.dart';
import '../../discover/data/discover_repository.dart';
import '../../progress/data/progress_repository.dart';
import '../../rooms/data/rooms_repository.dart';
import '../../social/data/social_repository.dart';
import '../../studio/data/studio_repository.dart';

/// Bottom tabs, one job each: Home (play now) · Discover (browse) · Together
/// (play with people) · Studio (create) · Me (progress, library, account).
/// Together and Studio hide with their flags.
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
    final c = context.colors;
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
    final tabs = <_Tab>[
      _Tab(0, l10n.tabHome, Icons.home_outlined, Icons.home_rounded),
      _Tab(1, l10n.tabDiscover, Icons.explore_outlined, Icons.explore_rounded),
      if (roomsOn) _Tab(2, l10n.tabLive, Icons.groups_outlined, Icons.groups_rounded),
      if (studioOn) _Tab(3, l10n.tabStudio, Icons.brush_outlined, Icons.brush_rounded),
      _Tab(4, l10n.tabMe, Icons.account_circle_outlined, Icons.account_circle_rounded),
    ];
    final current = tabs
        .indexWhere((t) => t.branch == shell.currentIndex)
        .clamp(0, tabs.length - 1);
    return LammaBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: StatusBarScrim(child: shell),
        bottomNavigationBar: NavigationBar(
          selectedIndex: current,
          onDestinationSelected: (i) {
            ref.read(hapticsProvider).tap();
            shell.goBranch(tabs[i].branch, initialLocation: tabs[i].branch == shell.currentIndex);
          },
          destinations: [
            for (final t in tabs)
              NavigationDestination(
                icon: Icon(t.icon),
                selectedIcon: PopIn(
                  key: ValueKey('tab-${t.branch}-${current == tabs.indexOf(t)}'),
                  child: Icon(t.activeIcon, color: c.saffron),
                ),
                label: t.label,
              ),
          ],
        ),
      ),
    );
  }
}

class _Tab {
  const _Tab(this.branch, this.label, this.icon, this.activeIcon);

  final int branch;
  final String label;
  final IconData icon;
  final IconData activeIcon;
}
