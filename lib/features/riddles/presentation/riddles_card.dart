import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/riddles_repository.dart';
import '../domain/riddles.dart';

/// The month of riddles on either side of Home, in one line that says what there is to do
/// now. Home leaves it out while [riddleMonthProvider] has no month.
class RiddlesCard extends ConsumerWidget {
  const RiddlesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(riddleMonthProvider).value;
    final season = month?.season;
    if (month == null || season == null) return const SizedBox.shrink();
    return FeatureCard(
      key: const ValueKey('riddles-entry'),
      art: (size) => Fanous(size: size),
      hue: PaneHue.amethyst,
      title: context.l10n.riddlesTitle,
      subtitle: riddlesLine(context.l10n, month, season),
      onTap: () {
        ref.read(analyticsProvider).track('riddles_open', props: {'night': season.tonight});
        unawaited(context.push(Routes.riddles));
      },
    );
  }
}

/// What the month asks of the player right now.
String riddlesLine(L10n l10n, RiddleMonth month, RiddleSeason season) {
  if (season.finished) return l10n.riddlesCardOver;
  final tonight = month.tonight;
  if (tonight == null) {
    final first = month.onThisPhone(season.firstOpensAt).toLocal();
    final now = DateTime.now();
    final days = DateTime.utc(
      first.year,
      first.month,
      first.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    return l10n.riddlesCardSoon(days < 0 ? 0 : days);
  }
  return tonight.answer == null ? l10n.riddlesCardTonight(tonight.night) : l10n.riddlesCardDone;
}
