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
    final answered = ref.watch(
      session.select(
        (s) => <String, bool?>{
          for (final a in s.answers.values)
            if (a.payload case RegionAnswer(:final regionId)) regionId: a.correct,
        },
      ),
    );
    final revealPoint = ref.watch(
      session.select((s) {
        final r = s.isRevealing ? s.lastAnswer?.reveal : null;
        final lat = r?.lat;
        final lng = r?.lng;
        return lat == null || lng == null ? null : GlobePoint(lat, lng);
      }),
    );
    final current = openIds.isEmpty ? null : items.firstWhere((i) => i.id == openIds.first);
    final notifier = ref.read(session.notifier);
    return Column(
      children: [
        PromptBanner(item: current, index: items.length - openIds.length, total: items.length),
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
                  onRegionTap: (id) => playFeedback(ref, notifier.answerRegion(id)),
                  onConfirmPoint: (lat, lng) => playFeedback(ref, notifier.answerPoint(lat, lng)),
                  fallback: (_) => FlatMapBoard(args: args),
                ),
        ),
      ],
    );
  }
}
