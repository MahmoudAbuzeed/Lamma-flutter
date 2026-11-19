import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../../../../core/errors/error_presenter.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/audio/haptics_service.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../discover/data/discover_repository.dart';
import '../../../play/data/play_difficulty_controller.dart';
import '../../../quiz/data/quiz_repository.dart';
import '../../../quiz/domain/mode.dart';
import '../../../quiz/presentation/mode_card.dart';

/// "Play your way": the official solo modes as flip cards. Play on a card's back draws a
/// random quiz the mode applies to and opens it with the mode preselected.
class ModeRail extends ConsumerStatefulWidget {
  const ModeRail({super.key});

  /// Room-only modes are left to the party side of Home.
  static const priority = [
    'speed-run',
    'minefield',
    'sudden-death',
    'wager-party',
    'trivia-bingo',
    'classic',
    'forced-order',
    'random-order',
    'buzzer',
  ];

  static List<Mode> pick(List<Mode> all) {
    final bySlug = {
      for (final m in all)
        if (m.isOfficial && m.slug != null) m.slug!: m,
    };
    return [
      for (final slug in priority)
        if (bySlug[slug] != null) bySlug[slug]!,
    ].take(6).toList();
  }

  @override
  ConsumerState<ModeRail> createState() => _ModeRailState();
}

class _ModeRailState extends ConsumerState<ModeRail> {
  String? _playingRef;

  Future<void> _play(Mode mode) async {
    if (_playingRef != null) return;
    setState(() => _playingRef = mode.ref);
    try {
      final formats = mode.applicableFormats;
      final format = formats.isEmpty ? null : formats[math.Random().nextInt(formats.length)];
      final lang = ref.read(localeControllerProvider).wire;
      final difficulty = ref.read(playDifficultyControllerProvider);
      final card = await ref
          .read(discoverRepositoryProvider)
          .random(lang: lang, format: format, difficulty: difficulty.level?.wire);
      if (!mounted) return;
      if (card == null) {
        showToast(context, context.l10n.noQuizForMode);
        return;
      }
      ref
          .read(analyticsProvider)
          .track(
            'mode_card_play',
            props: {'mode': mode.ref, 'format': format, 'difficulty': difficulty.wire},
          );
      unawaited(context.push(Routes.quiz(card.id, modeId: mode.ref)));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _playingRef = null);
    }
  }

  void _flipped(Mode mode, bool back) {
    ref.read(hapticsProvider).light();
    if (back) ref.read(analyticsProvider).track('mode_card_flip', props: {'mode': mode.ref});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final modes = ref.watch(modesProvider());
    final all = modes.value;
    if (all == null && modes.hasError) return const SizedBox.shrink();
    final list = all == null ? null : ModeRail.pick(all);
    if (list != null && list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: l10n.playYourWay, subtitle: l10n.modesRailHint),
        const SizedBox(height: LammaSpace.sm),
        SizedBox(
          height: ModeCard.railHeight(context),
          child: list == null
              ? const _Bones()
              : ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.md),
                  itemBuilder: (context, i) {
                    final m = list[i];
                    return StaggerIn(
                      index: i,
                      horizontal: true,
                      child: ModeCard(
                        mode: m,
                        playing: _playingRef == m.ref,
                        onPlay: () => _play(m),
                        onFlipped: (back) => _flipped(m, back),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// Plain placeholder cards under the shimmer; the painted mascot does not skeletonize well.
class _Bones extends StatelessWidget {
  const _Bones();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Skeletonizer(
      effect: ShimmerEffect(baseColor: c.surface, highlightColor: c.surfaceRaised),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
        itemCount: 3,
        separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.md),
        itemBuilder: (context, _) => SizedBox(
          width: ModeCard.railWidth,
          child: GlowCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Skeleton.leaf(child: SizedBox.square(dimension: 32)),
                const SizedBox(height: 8),
                Text('Mode name', style: LammaType.titleLg, maxLines: 1),
                Text(
                  'One line about the rules and a second one',
                  style: LammaType.labelSm,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
