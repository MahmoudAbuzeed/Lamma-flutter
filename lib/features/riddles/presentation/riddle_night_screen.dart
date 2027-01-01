import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/media/picture_cache.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../play/domain/answer_payload.dart';
import '../../play/inputs/discrete_inputs.dart';
import '../../play/prompts/covered_picture.dart';
import '../../play/renderers/globe_quiz_board.dart';
import '../../play/renderers/pin_words.dart';
import '../../play/renderers/place_photo.dart';
import '../../progress/data/progress_repository.dart';
import '../../quiz/domain/quiz_document.dart';
import '../data/riddles_repository.dart';
import '../domain/riddles.dart';

/// One night: the riddle, the player's one answer to it, then how it went and why.
class RiddleNightScreen extends ConsumerStatefulWidget {
  const RiddleNightScreen({required this.night, super.key});

  final int night;

  /// A hidden picture is whole after this long; the server scores it over the same time.
  static const Duration hiddenTime = Duration(seconds: 20);

  @override
  ConsumerState<RiddleNightScreen> createState() => _RiddleNightScreenState();
}

class _RiddleNightScreenState extends ConsumerState<RiddleNightScreen> {
  /// When the covered picture came up, once it was loaded: its clock is not spent on the network.
  DateTime? _shownAt;
  bool _loadingPhoto = false;
  AnswerPayload? _sent;
  RiddleResult? _result;

  Future<void> _showPhoto(String url) async {
    if (_loadingPhoto || _shownAt != null) return;
    _loadingPhoto = true;
    await precacheImage(
      pictureProvider(url),
      context,
      onError: (_, _) {},
    ).timeout(const Duration(seconds: 5), onTimeout: () {});
    if (mounted) setState(() => _shownAt = DateTime.now());
  }

  Future<void> _answer(Riddle riddle, AnswerPayload payload) async {
    if (_sent != null || _result != null) return;
    final since = _shownAt;
    setState(() => _sent = payload);
    try {
      final result = await ref
          .read(riddlesRepositoryProvider)
          .answer(
            riddle.night,
            payload.toJson(),
            latencyMs: since == null ? null : DateTime.now().difference(since).inMilliseconds,
          );
      if (!mounted) return;
      setState(() => _result = result);
      playFeedback(
        ref,
        // A pin that is off the place is not told off: it has points for being near.
        riddle.kind == RiddleKind.where && !result.isCorrect ? null : result.isCorrect,
        at: context,
      );
      ref
        ..read(analyticsProvider).track(
          'riddle_answer',
          props: {'night': riddle.night, 'kind': riddle.kind.name, 'correct': result.isCorrect},
        )
        ..invalidate(riddleMonthProvider)
        ..invalidate(riddleTableProvider)
        ..invalidate(progressProvider);
    } catch (e) {
      if (!mounted) return;
      // Nothing was used up: the same tap can be made again.
      setState(() => _sent = null);
      showError(context, e);
    }
  }

  void _back() => context.canPop() ? context.pop() : context.go(Routes.riddles);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final data = ref.watch(riddleProvider(widget.night));
    final riddle = data.value;
    final item = riddle?.item;
    final result = _result ?? riddle?.answer;
    final Widget body;
    if (riddle != null && item != null) {
      final payload = _sent ?? AnswerPayload.fromJson(result?.payload ?? const {});
      body = riddle.kind == RiddleKind.where
          ? _WhereNight(
              riddle: riddle,
              item: item,
              result: result,
              pin: payload is PointAnswer ? payload : null,
              enabled: _sent == null && result == null,
              onAnswer: (p) => _answer(riddle, p),
            )
          : _choices(context, riddle, item, result, payload);
    } else if (!data.hasError) {
      body = const Center(child: Mascot(size: 120, mood: MascotMood.thinking));
    } else {
      body = Center(
        child: EmptyState(
          mood: MascotMood.sad,
          title: describeError(context, data.error!),
          actionLabel: l10n.retry,
          onAction: () => ref.invalidate(riddleProvider(widget.night)),
        ),
      );
    }
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.riddlesNight(widget.night)),
      body: body,
      bottom: riddle == null || result == null
          ? null
          : _ResultPanel(riddle: riddle, result: result, onBack: _back),
    );
  }

  /// A riddle of words or a covered photo, and its four choices.
  Widget _choices(
    BuildContext context,
    Riddle riddle,
    QuizItem item,
    RiddleResult? result,
    AnswerPayload? payload,
  ) {
    final c = context.colors;
    final photo = riddle.photo;
    final url = photo?.mediaLink;
    if (riddle.kind == RiddleKind.hidden && result == null && url != null) {
      unawaited(_showPhoto(url));
    }
    final picked = payload is OptionAnswer ? payload.optionId : null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        LammaSpace.gutter,
        LammaSpace.sm,
        LammaSpace.gutter,
        LammaSpace.xl,
      ),
      children: [
        if (result == null) _Notes(riddle: riddle),
        if (riddle.kind == RiddleKind.hidden)
          CoveredPicture(
            url: url,
            seed: '${item.id}:${photo?.assetId ?? ''}',
            shownAt: _shownAt,
            total: RiddleNightScreen.hiddenTime,
            uncovered: result != null,
            credit: result == null ? null : photo?.attribution,
          )
        else
          GlowCard(
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.xl),
            child: Text(
              item.prompt.text ?? '',
              style: LammaType.titleLg.copyWith(color: c.textPrimary, height: 1.9),
              textAlign: TextAlign.center,
              textDirection: AppLocale.directionFor(riddle.lang),
            ),
          ),
        const SizedBox(height: LammaSpace.lg),
        Directionality(
          textDirection: AppLocale.directionFor(riddle.lang),
          child: McqOptions(
            options: item.input.options ?? const [],
            picked: picked,
            pickState: switch (result?.isCorrect) {
              true => PickState.correct,
              false => PickState.wrong,
              null => PickState.pending,
            },
            correctId: result?.reveal?.optionId,
            onPick: (o) => _answer(riddle, OptionAnswer(o.id)),
          ),
        ),
      ],
    );
  }
}

/// Above an open riddle: what to do, that there is one answer, and that a past night is worth half.
class _Notes extends StatelessWidget {
  const _Notes({required this.riddle});

  final Riddle riddle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final ask = switch (riddle.kind) {
      RiddleKind.hidden => l10n.riddlesAskHidden,
      RiddleKind.where => l10n.riddlesAskWhere,
      _ => null,
    };
    final rules = [l10n.riddlesOneTry, if (riddle.late) l10n.riddlesLate].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.md),
      child: Column(
        children: [
          if (ask != null)
            Text(
              ask,
              style: LammaType.titleMd.copyWith(color: c.textPrimary),
              textAlign: TextAlign.center,
            ),
          Text(
            rules,
            style: LammaType.bodyMd.copyWith(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// A photo of a place over the globe. It does not scroll, so a drag always turns the globe.
class _WhereNight extends StatelessWidget {
  const _WhereNight({
    required this.riddle,
    required this.item,
    required this.result,
    required this.pin,
    required this.enabled,
    required this.onAnswer,
  });

  final Riddle riddle;
  final QuizItem item;
  final RiddleResult? result;
  final PointAnswer? pin;
  final bool enabled;
  final ValueChanged<AnswerPayload> onAnswer;

  @override
  Widget build(BuildContext context) {
    final photo = riddle.photo;
    final map = riddle.doc.mapAssetId;
    final right = result?.reveal;
    final lat = right?.lat;
    final lng = right?.lng;
    final mine = pin;
    return LayoutBuilder(
      builder: (context, box) => Column(
        children: [
          if (result == null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
              child: _Notes(riddle: riddle),
            ),
          PlacePhoto(
            url: photo?.mediaLink,
            credit: photo?.attribution,
            height: (box.maxHeight * 0.34).clamp(84, 240),
          ),
          if (map != null)
            Expanded(
              child: GlobeQuizBoard(
                mapAssetId: map,
                regions: const <Region>[],
                pointMode: true,
                itemKey: item.id,
                initialPin: mine == null ? null : GlobePoint(mine.lat, mine.lng),
                enabled: enabled,
                showDock: enabled,
                revealPoint: lat == null || lng == null ? null : GlobePoint(lat, lng),
                onConfirmPoint: (la, lo) => onAnswer(PointAnswer(la, lo)),
                fallback: (_) => const Center(child: Mascot(size: 100, mood: MascotMood.sad)),
              ),
            ),
        ],
      ),
    );
  }
}

/// How the answer went: the verdict, the points, the answer in words and the story behind it.
class _ResultPanel extends StatelessWidget {
  const _ResultPanel({required this.riddle, required this.result, required this.onBack});

  final Riddle riddle;
  final RiddleResult result;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final where = riddle.kind == RiddleKind.where;
    final km = where
        ? pinDistanceKm(AnswerPayload.fromJson(result.payload ?? const {}), result.reveal)
        : null;
    final scored = result.points > 0;
    final tone = scored
        ? c.correct
        : where
        ? c.textPrimary
        : c.wrong;
    final verdict = where
        ? pinVerdict(l10n, km)
        : result.isCorrect
        ? l10n.answerRight
        : l10n.answerWrong;
    final radius = Radius.circular(LammaRadius.xl + context.feel.radiusBoost);
    final direction = AppLocale.directionFor(riddle.lang);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          scored
              ? c.correctSoft
              : where
              ? c.surfaceRaised
              : c.wrongSoft,
          c.surface,
        ),
        borderRadius: BorderRadius.vertical(top: radius),
      ),
      child: SafeArea(
        top: false,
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
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.36),
                child: SingleChildScrollView(
                  child: Semantics(
                    liveRegion: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            if (result.emoji case final art?) ...[
                              if (art == '🏮')
                                const Fanous(size: 52)
                              else
                                LammaEmoji(art, size: 44),
                              const SizedBox(width: LammaSpace.md),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(verdict, style: LammaType.titleLg.copyWith(color: tone)),
                                  Text(
                                    l10n.riddlesAnswerIs(result.answer),
                                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                                  ),
                                  if (where && km != null)
                                    Text(
                                      pinDistanceLine(l10n, km),
                                      style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                                    ),
                                ],
                              ),
                            ),
                            if (scored) ...[
                              const SizedBox(width: LammaSpace.sm),
                              Text(
                                l10n.riddlesPoints(result.points),
                                style: LammaType.titleMd.copyWith(color: tone),
                              ),
                            ],
                          ],
                        ),
                        if (result.fact case final fact?) ...[
                          const SizedBox(height: LammaSpace.sm),
                          Text(
                            fact,
                            style: LammaType.bodyLg.copyWith(color: c.textPrimary),
                            textDirection: direction,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: LammaSpace.md),
              LammaButton(
                key: const ValueKey('riddle-back'),
                label: l10n.riddlesBack,
                trailing: const Icon(LammaIcons.arrowForward),
                onPressed: onBack,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
