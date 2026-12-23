import 'dart:async';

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
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/guest_name_sheet.dart';
import '../../progress/data/progress_repository.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../rooms/data/pending_invites.dart';
import '../../rooms/presentation/party_home.dart';
import '../data/mystery_card_controller.dart';
import 'solo_home.dart';
import 'widgets/home_widgets.dart';

/// Home has two sides under one header: [SoloHome] (what do I play now) and [PartyHome]
/// (who do I play with). The switch under the header picks the side; with no party features
/// on, there is no switch and Home is the solo side.
class HomeTab extends ConsumerWidget {
  const HomeTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final user = ref.watch(authControllerProvider.select((s) => s.user));
    final progress = ref.watch(progressProvider);
    final partyAvailable = ref.watch(partyAvailableProvider);
    final appMode = ref.watch(effectiveAppModeProvider);
    final roomsOn = ref.watch(flagProvider(FlagKeys.rooms));
    ref.watch(pendingInvitesProvider);
    final invites = roomsOn ? ref.read(pendingInvitesProvider.notifier).fresh.length : 0;
    final isGuest = user?.isGuest ?? true;
    // A guest who chose a name is greeted by it, as a member is.
    final unnamed = user == null || (isGuest && isDefaultGuestName(user.name));
    final name = user == null ? '' : (unnamed ? l10n.guest : user.displayName.split(' ').first);
    ref
      // A finished play bumps progress; the Continue rail should follow, whichever side shows.
      ..listen(progressVersionProvider, (_, _) => ref.invalidate(playHistoryProvider))
      // Holds the lucky card's draw while the party side is up.
      ..listen(mysteryCardControllerProvider, (_, _) {})
      ..listen(effectiveAppModeProvider, (_, _) {
        if (!context.mounted) return;
        final scroll = PrimaryScrollController.maybeOf(context);
        if (scroll != null && scroll.hasClients) scroll.jumpTo(0);
      });

    void switchTo(AppMode next) {
      ref.read(hapticsProvider).tap();
      unawaited(ref.read(appModeControllerProvider.notifier).set(next));
      ref.read(analyticsProvider).track('app_mode_switched', props: {'app_mode': next.name});
    }

    return RefreshIndicator(
      color: c.saffron,
      backgroundColor: c.surface,
      onRefresh: () async {
        ref.invalidate(progressProvider);
        await (appMode == AppMode.party ? PartyHome.refresh(ref) : SoloHome.refresh(ref));
      },
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: HomeHeader(
              name: unnamed ? '' : user.displayName,
              greeting: l10n.hello(name),
              avatarUrl: user?.avatarUrl,
              progress: progress.value,
              onProfile: () => context.go(Routes.me),
            ),
          ),
          if (partyAvailable)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                LammaSpace.gutter,
                0,
                LammaSpace.gutter,
                LammaSpace.lg,
              ),
              sliver: SliverToBoxAdapter(
                child: AppModeSwitch(
                  value: appMode,
                  invites: invites,
                  streakAtRisk: progress.value?.streak?.atRisk ?? false,
                  onChanged: switchTo,
                ),
              ),
            ),
          _SideEntrance(
            appMode: appMode,
            sliver: appMode == AppMode.party ? const PartyHome() : const SoloHome(),
          ),
          SliverToBoxAdapter(
            child: SizedBox(height: LammaSpace.xl + MediaQuery.paddingOf(context).bottom),
          ),
        ],
      ),
    );
  }
}

/// Brings a side of Home in: its sections are dealt in order ([HomeEntry]), up from below
/// when Home opens and from the side the switch moved to after a flip. Each section fades
/// itself in, so the side as a whole never blinks to empty. With motion off nothing plays.
class _SideEntrance extends StatefulWidget {
  const _SideEntrance({required this.appMode, required this.sliver});

  final AppMode appMode;
  final Widget sliver;

  @override
  State<_SideEntrance> createState() => _SideEntranceState();
}

class _SideEntranceState extends State<_SideEntrance> with SingleTickerProviderStateMixin {
  /// How long a section built now still joins the entrance.
  late final AnimationController _window = AnimationController(vsync: this, duration: Motion.slow);
  HomeEntranceFrom _from = HomeEntranceFrom.below;
  bool _opened = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_opened) return;
    _opened = true;
    if (context.motion.structure) _window.forward();
  }

  @override
  void didUpdateWidget(_SideEntrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.appMode == widget.appMode || !context.motion.structure) return;
    _from = widget.appMode == AppMode.party ? HomeEntranceFrom.end : HomeEntranceFrom.start;
    _window.forward(from: 0);
  }

  @override
  void dispose() {
    _window.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      HomeEntrance(from: _from, window: _window, child: widget.sliver);
}
