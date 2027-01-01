import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/quiz_document.dart';
import '../domain/answer_payload.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import '../inputs/discrete_inputs.dart';
import 'common.dart';
import 'flat_map_board.dart';
import 'globe_quiz_board.dart';
import 'paged_renderer.dart';
import 'pin_words.dart';
import 'place_photo.dart';

/// «فين ده؟» played alone: the photo over the globe, and a pin to put where it was taken. Once
/// the pin is sent the globe turns to show it with the right place, and the panel under it
/// names the place and says how far the pin was. Nothing moves on until the player does.
class PinBoard extends ConsumerWidget {
  const PinBoard({required this.args, super.key});

  final PlayArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = playSessionProvider(args);
    final notifier = ref.read(session.notifier);
    final item = ref.watch(session.select((s) => s.currentItem));
    final index = ref.watch(session.select((s) => s.currentIndex));
    final total = ref.watch(session.select((s) => s.items.length));
    final canAnswer = ref.watch(session.select((s) => s.canAnswer));
    final mapId = ref.watch(session.select((s) => s.doc?.mapAssetId));
    // A pack about one country names its regions, and the globe opens on them.
    final regions = ref.watch(session.select((s) => s.doc?.regions));
    if (item == null || mapId == null) return const SizedBox.shrink();
    final answer = ref.answerOf(args, item.id);
    final answered = answer != null;
    final right = answer?.reveal;
    final lat = right?.lat;
    final lng = right?.lng;
    final photoId = item.prompt.mediaId ?? item.mediaId;
    return Column(
      children: [
        Expanded(
          child: SafeArea(
            top: false,
            left: false,
            right: false,
            bottom: !answered,
            child: LayoutBuilder(
              builder: (context, box) => Column(
                children: [
                  PlacePhoto(
                    url: ref.mediaUrl(args, photoId),
                    credit: ref.mediaCredit(args, photoId),
                    // The globe takes the room once there is something to see on it.
                    height: (box.maxHeight * (answered ? 0.28 : 0.38)).clamp(96, 260),
                    number: index + 1,
                    total: total,
                  ),
                  Expanded(
                    child: GlobeQuizBoard(
                      mapAssetId: mapId,
                      regions: regions ?? const <Region>[],
                      pointMode: true,
                      itemKey: item.id,
                      enabled: canAnswer && !answered,
                      showDock: !answered,
                      revealPoint: lat == null || lng == null ? null : GlobePoint(lat, lng),
                      // A pin put down and not sent still counts when time runs out.
                      onPinMoved: (la, lo) => notifier.setPending(item.id, PointAnswer(la, lo)),
                      onConfirmPoint: (la, lo) =>
                          playFeedback(ref, notifier.answerPoint(la, lo), at: context),
                      fallback: (_) => FlatMapBoard(args: args),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (answer != null)
          _PinPanel(key: ValueKey(item.id), args: args, answer: answer, input: item.input),
      ],
    );
  }
}

/// What a sent pin says back: the place, how far the pin was and the points, once the server
/// has said where the place is, and the way on.
class _PinPanel extends ConsumerWidget {
  const _PinPanel({required this.args, required this.answer, required this.input, super.key});

  final PlayArgs args;
  final ItemAnswer answer;
  final ItemInput input;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final session = playSessionProvider(args);
    final ends = ref.watch(session.select((s) => s.nextEndsPlay));
    final known = answer.reveal?.lat != null;
    final km = pinDistanceKm(answer.payload, answer.reveal);
    final reach = pinReachKm(input, ref.watch(session.select((s) => s.rules.tolerance.mapReachKm)));
    // Near enough for points is good news; the rest is said without a red mark.
    final scored = km != null && (reach == null || km < reach);
    final tone = !known
        ? c.textSecondary
        : scored
        ? c.correct
        : c.textPrimary;
    final place = answer.explanation;
    final radius = Radius.circular(LammaRadius.xl + context.feel.radiusBoost);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(known && scored ? c.correctSoft : c.surfaceRaised, c.surface),
        borderRadius: BorderRadius.vertical(top: radius),
      ),
      child: SafeArea(
        top: false,
        left: false,
        right: false,
        minimum: const EdgeInsets.only(bottom: LammaSpace.md),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            LammaSpace.lg,
            LammaSpace.gutter,
            0,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedSize(
                duration: context.motion.structure ? Motion.base : Duration.zero,
                curve: Motion.emphasized,
                alignment: Alignment.topCenter,
                child: !known
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(bottom: LammaSpace.md),
                        child: Semantics(
                          liveRegion: true,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (place != null)
                                Text(
                                  place,
                                  style: LammaType.titleLg.copyWith(color: c.textPrimary),
                                ),
                              const SizedBox(height: LammaSpace.xs),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      km == null || km <= mapOnTheSpotKm
                                          ? pinVerdict(l10n, km)
                                          : '${pinVerdict(l10n, km, reach: reach)} · ${pinDistanceLine(l10n, km)}',
                                      style: LammaType.titleMd.copyWith(color: tone),
                                    ),
                                  ),
                                  const SizedBox(width: LammaSpace.sm),
                                  Text(
                                    '+${answer.points}',
                                    style: LammaType.statMd.copyWith(color: tone),
                                    textDirection: TextDirection.ltr,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
              LammaButton(
                key: AnswerPanel.nextKey,
                label: ends ? l10n.seeResult : l10n.next,
                trailing: const Icon(LammaIcons.arrowForward),
                onPressed: ref.read(session.notifier).nextItem,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
