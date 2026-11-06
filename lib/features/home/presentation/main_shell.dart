import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';

/// Bottom tabs: Home · Discover · Live · Studio · Me. Studio and Live hide
/// with their flags.
class MainShell extends ConsumerWidget {
  const MainShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final studioOn = ref.watch(flagProvider(FlagKeys.studio));
    final roomsOn =
        ref.watch(flagProvider(FlagKeys.rooms)) || ref.watch(flagProvider(FlagKeys.showdown));
    final tabs = <_Tab>[
      _Tab(0, l10n.tabHome, Icons.home_outlined, Icons.home_rounded),
      _Tab(1, l10n.tabDiscover, Icons.explore_outlined, Icons.explore_rounded),
      if (roomsOn) _Tab(2, l10n.tabLive, Icons.sensors_rounded, Icons.sensors_rounded),
      if (studioOn) _Tab(3, l10n.tabStudio, Icons.brush_outlined, Icons.brush_rounded),
      _Tab(4, l10n.tabMe, Icons.account_circle_outlined, Icons.account_circle_rounded),
    ];
    final current = tabs
        .indexWhere((t) => t.branch == shell.currentIndex)
        .clamp(0, tabs.length - 1);
    return LammaBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: shell,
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
