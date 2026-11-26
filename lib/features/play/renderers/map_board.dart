import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/quiz_document.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../domain/answer_payload.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import '../inputs/discrete_inputs.dart';
import 'common.dart';
import 'flat_map_board.dart';
import 'globe_quiz_board.dart';

/// MAP: the prompt banner over the 3D globe; the flat SVG board is the
/// fallback for assets without globe data.
class MapBoard extends ConsumerWidget {
  const MapBoard({required this.args, super.key});

  final PlayArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = playSessionProvider(args);
    final mapId = ref.watch(session.select((s) => s.doc?.mapAssetId));
    final regions = ref.watch(session.select((s) => s.doc?.regions ?? const <Region>[]));
    final items = ref.watch(session.select((s) => s.items));
    final openIds = ref.watch(session.select((s) => s.openItemIds));
    final canAnswer = ref.watch(session.select((s) => s.canAnswer));
    final revealing = ref.watch(session.select((s) => s.isRevealing));
    final lastId = ref.watch(session.select((s) => s.lastAnsweredId));
    final answered = ref.watch(session.select(regionMarksOf));
    final revealPoint = ref.watch(
      session.select((s) {
        final r = s.isRevealing ? s.lastAnswer?.reveal : null;
        final lat = r?.lat;
        final lng = r?.lng;
        return lat == null || lng == null ? null : GlobePoint(lat, lng);
      }),
    );
    QuizItem? byId(String? id) {
      if (id == null) return null;
      for (final i in items) {
        if (i.id == id) return i;
      }
      return null;
    }

    // Through the reveal hold the banner keeps the prompt that was just answered.
    final current =
        (revealing ? byId(lastId) : null) ?? byId(openIds.isEmpty ? null : openIds.first);
    final done = items.length - openIds.length;
    final index = revealing && done > 0 ? done - 1 : done;
    final notifier = ref.read(session.notifier);
    return Column(
      children: [
        PromptBanner(item: current, index: index, total: items.length),
        Expanded(
          child: mapId == null
              ? FlatMapBoard(args: args)
              : GlobeQuizBoard(
                  mapAssetId: mapId,
                  regions: regions,
                  answered: answered,
                  enabled: current != null && canAnswer,
                  pointMode: current?.input.kind == InputKind.pointMap,
                  itemKey: current?.id,
                  revealPoint: revealPoint,
                  onRegionTap: (id) => playFeedback(ref, notifier.answerRegion(id), at: context),
                  onConfirmPoint: (lat, lng) =>
                      playFeedback(ref, notifier.answerPoint(lat, lng), at: context),
                  fallback: (_) => FlatMapBoard(args: args),
                ),
        ),
      ],
    );
  }
}

/// Verdict tint per region. Countries answered right stay green for the rest of the quiz; the
/// country just tapped wrong (rose) and the one the prompt wanted (green) show only through the
/// reveal hold, so a wrong tap never locks a country that a later prompt asks for.
Map<String, bool?> regionMarksOf(PlaySessionState s) {
  final marks = <String, bool?>{};
  for (final a in s.answers.values) {
    if (a.payload case RegionAnswer(:final regionId) when a.correct == true) {
      marks[regionId] = true;
    }
  }
  final last = s.isRevealing ? s.lastAnswer : null;
  if (last != null && last.correct == false) {
    if (last.payload case RegionAnswer(:final regionId)) marks[regionId] = false;
    final right = last.reveal?.regionId;
    if (right != null) marks[right] = true;
  }
  return marks;
}
