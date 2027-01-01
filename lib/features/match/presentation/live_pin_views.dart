import 'package:flutter/material.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../play/domain/answer_payload.dart';
import '../../play/renderers/globe_quiz_board.dart';
import '../../play/renderers/pin_words.dart';
import '../../play/renderers/place_photo.dart';
import '../../quiz/domain/quiz_document.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../data/match_controller.dart';
import '../domain/match_models.dart';
import 'party/party_format.dart' show matchMediaUrl, matchPictureId, matchPreload;

/// A live question answered with a pin on the globe.
bool isPinItem(MatchItem? item) =>
    item != null && item.item.input.kind == InputKind.pointMap && item.mapAssetId != null;

/// «فين ده؟» in a room, while the question is open: the photo over the globe. It does not
/// scroll, so a drag always turns the globe.
class LivePinQuestion extends StatelessWidget {
  const LivePinQuestion({
    required this.item,
    required this.m,
    required this.canAct,
    required this.onAnswer,
    required this.onPending,
    super.key,
  });

  final MatchItem item;
  final LiveMatchState m;
  final bool canAct;
  final Future<void> Function(AnswerPayload) onAnswer;

  /// The pin as it stands, which goes out as the answer if time runs out first.
  final ValueChanged<AnswerPayload?> onPending;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final photo = matchPictureId(item);
    final mine = m.myAnswer;
    return LayoutBuilder(
      builder: (context, box) => Column(
        children: [
          PlacePhoto(
            url: matchMediaUrl(item, photo),
            credit: matchPreload(item, photo)?.attribution,
            height: (box.maxHeight * 0.36).clamp(84, 240),
          ),
          Expanded(
            child: GlobeQuizBoard(
              mapAssetId: item.mapAssetId!,
              regions: item.regions ?? const <Region>[],
              pointMode: true,
              itemKey: 'pin-${item.itemIdx}',
              initialPin: mine is PointAnswer ? GlobePoint(mine.lat, mine.lng) : null,
              enabled: canAct,
              showDock: canAct,
              onPinMoved: (lat, lng) => onPending(PointAnswer(lat, lng)),
              onConfirmPoint: (lat, lng) => onAnswer(PointAnswer(lat, lng)),
              fallback: (_) => const Center(child: Mascot(size: 100, mood: MascotMood.sad)),
            ),
          ),
          if (mine != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                LammaSpace.gutter,
                LammaSpace.xs,
                LammaSpace.gutter,
                LammaSpace.md,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(LammaIcons.checkCircle, color: c.correct, size: LammaIconSize.md),
                  const SizedBox(width: LammaSpace.sm),
                  Flexible(
                    child: Text(
                      l10n.pinSent,
                      style: LammaType.labelLg.copyWith(color: c.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// One player's pin at the reveal, nearest first.
typedef PinResult = ({String userId, String name, GlobePoint? at, double? km, int points});

/// Everyone's pins with how far each one was: the nearest first, those with no pin last.
List<PinResult> pinResultsOf(LiveMatchState m) {
  final right = m.reveal?.correct;
  final results = [
    for (final p in m.reveal?.perPlayer ?? const <PlayerReveal>[])
      if ((p.payload?['lat'], p.payload?['lng']) case (final num lat, final num lng))
        (
          userId: p.userId,
          name: m.standingOf(p.userId)?.name ?? '',
          at: GlobePoint(lat.toDouble(), lng.toDouble()),
          km: pinDistanceKm(PointAnswer(lat.toDouble(), lng.toDouble()), right),
          points: p.points,
        )
      else
        (
          userId: p.userId,
          name: m.standingOf(p.userId)?.name ?? '',
          at: null,
          km: null,
          points: p.points,
        ),
  ];
  return results..sort((a, b) {
    final by = (a.km ?? double.infinity).compareTo(b.km ?? double.infinity);
    return by != 0 ? by : a.name.compareTo(b.name);
  });
}

/// «فين ده؟» in a room, once time is up: every pin on the globe with its number, a line from
/// each to the right place, and the list those numbers stand for.
class LivePinReveal extends StatelessWidget {
  const LivePinReveal({required this.item, required this.m, required this.myId, super.key});

  final MatchItem item;
  final LiveMatchState m;
  final String myId;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final results = pinResultsOf(m);
    final right = m.reveal?.correct;
    final lat = right?.lat;
    final lng = right?.lng;
    final photo = matchPictureId(item);
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
            child: Row(
              children: [
                SizedBox(
                  width: 116,
                  child: PlacePhoto(
                    url: matchMediaUrl(item, photo),
                    height: 78,
                    margin: EdgeInsets.zero,
                  ),
                ),
                const SizedBox(width: LammaSpace.md),
                Expanded(
                  child: Text(
                    m.reveal?.explanation ?? '',
                    style: LammaType.titleLg.copyWith(color: c.textPrimary),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: GlobeQuizBoard(
              mapAssetId: item.mapAssetId!,
              regions: item.regions ?? const <Region>[],
              pointMode: true,
              itemKey: 'pins-${item.itemIdx}',
              enabled: false,
              showDock: false,
              revealPoint: lat == null || lng == null ? null : GlobePoint(lat, lng),
              pins: [
                for (final (i, r) in results.indexed)
                  if (r.at case final GlobePoint at)
                    GlobePin(at, '${i + 1}', mine: r.userId == myId),
              ],
              fallback: (_) => const Center(child: Mascot(size: 100, mood: MascotMood.sad)),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: box.maxHeight * 0.36),
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(
                LammaSpace.gutter,
                LammaSpace.sm,
                LammaSpace.gutter,
                LammaSpace.md,
              ),
              itemCount: results.length,
              separatorBuilder: (_, _) => const SizedBox(height: LammaSpace.xs),
              itemBuilder: (context, i) =>
                  _PinRow(place: i + 1, result: results[i], mine: results[i].userId == myId),
            ),
          ),
        ],
      ),
    );
  }
}

class _PinRow extends StatelessWidget {
  const _PinRow({required this.place, required this.result, required this.mine});

  final int place;
  final PinResult result;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final km = result.km;
    final near = km != null && km <= mapOnTheSpotKm;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: mine ? c.saffron.withValues(alpha: 0.12) : c.surface,
        shape: LammaShape.squircle(
          LammaRadius.md,
          side: BorderSide(color: mine ? c.saffron : c.hairline),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: Text(
                km == null ? '–' : '$place',
                style: LammaType.statMd.copyWith(color: mine ? c.saffronText : c.textSecondary),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result.name,
                    style: LammaType.labelLg.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    pinDistanceLine(l10n, km),
                    style: LammaType.labelMd.copyWith(color: near ? c.correct : c.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            Text(
              '+${result.points}',
              style: LammaType.statMd.copyWith(color: result.points > 0 ? c.correct : c.textMuted),
              textDirection: TextDirection.ltr,
            ),
          ],
        ),
      ),
    );
  }
}
