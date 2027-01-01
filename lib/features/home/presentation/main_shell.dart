import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/app_mode/app_mode_controller.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/widgets/widgets.dart';
import '../../nearby/presentation/nearby_prompt.dart';
import '../../rooms/data/pending_invites.dart';
import '../../social/data/social_repository.dart';

/// Bottom tabs, one job each: Home (play, alone or with people) · Discover (browse) ·
/// Studio (create) · Me (progress, library, account). Studio hides with its flag. Home
/// wears the count of fresh room invites, Me the count of incoming friend requests.
class MainShell extends ConsumerStatefulWidget {
  const MainShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  static const _tabScreens = [Routes.home, Routes.discover, Routes.studio, Routes.me];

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
    final studioOn = ref.watch(flagProvider(FlagKeys.studio));
    final partyAvailable = ref.watch(partyAvailableProvider);
    final isGuest = ref.watch(authControllerProvider.select((s) => s.isGuest));
    ref.watch(pendingInvitesProvider);
    final invites = partyAvailable ? ref.read(pendingInvitesProvider.notifier).fresh.length : 0;
    final requests = isGuest
        ? 0
        : ref.watch(friendRequestsProvider.select((r) => r.value?.incoming.length ?? 0));
    final tabs = <(int, LammaNavItem)>[
      (
        0,
        LammaNavItem(
          label: l10n.tabHome,
          icon: LammaIcons.home,
          activeIcon: LammaIcons.homeActive,
          badge: invites,
        ),
      ),
      (
        1,
        LammaNavItem(
          label: l10n.tabDiscover,
          icon: LammaIcons.discover,
          activeIcon: LammaIcons.discoverActive,
        ),
      ),
      if (studioOn)
        (
          2,
          LammaNavItem(
            label: l10n.tabStudio,
            icon: LammaIcons.studio,
            activeIcon: LammaIcons.studioActive,
          ),
        ),
      (
        3,
        LammaNavItem(
          label: l10n.tabMe,
          icon: LammaIcons.me,
          activeIcon: LammaIcons.meActive,
          badge: requests,
        ),
      ),
    ];
    // Read here: the Scaffold takes the keyboard out of what its body sees.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final current = tabs.indexWhere((t) => t.$1 == shell.currentIndex).clamp(0, tabs.length - 1);
    return LammaBackground(
      ambient: true,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        body: StatusBarScrim(
          child: _NearbyOver(
            typing: typing,
            child: BottomBarScrim(child: shell),
          ),
        ),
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

/// The tabs with the card of a nearby room above the bar. It waits while the player types.
class _NearbyOver extends StatelessWidget {
  const _NearbyOver({required this.typing, required this.child});

  final bool typing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (!typing)
          Positioned(
            left: LammaSpace.gutter,
            right: LammaSpace.gutter,
            bottom: MediaQuery.paddingOf(context).bottom + LammaSpace.sm,
            child: const NearbyPrompt(),
          ),
      ],
    );
  }
}
