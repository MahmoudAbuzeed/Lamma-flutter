import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import 'play_keys.dart';

/// "+N" flies from the answered option to the score pill; a coin lands with it.
abstract final class ScoreFly {
  static void run(
    BuildContext context,
    WidgetRef ref,
    PlayArgs args, {
    required String itemId,
    required Offset from,
  }) {
    final points = ref.read(playSessionProvider(args)).answers[itemId]?.points ?? 0;
    final keys = PlayKeys.maybeOf(context);
    if (points <= 0 || keys == null) return;
    final c = context.colors;
    // Read now: the answered page usually turns away (and unmounts) before the coin lands.
    final sfx = ref.read(sfxServiceProvider);
    unawaited(
      FlyTo.runFrom(
        context,
        from: from,
        to: keys.scorePill,
        sprite: Text(
          '+$points',
          style: LammaType.titleLg.copyWith(color: c.saffronText),
          textDirection: TextDirection.ltr,
        ),
        onEachLanded: () => unawaited(sfx.play(Sfx.coin, volume: 0.6)),
      ),
    );
  }
}
