import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/audio/haptics_service.dart';
import '../../../../shared/audio/sfx_service.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';
import 'auth_backdrop.dart';

/// Nour's, the card's and the doodles' reactions, shared by every auth form screen.
mixin AuthStageReactions<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  final buddy = NourBuddyController();
  final cardShake = ShakeController();
  final doodles = DoodleController();

  List<String> get jokes {
    final l10n = context.l10n;
    return [l10n.nourJoke1, l10n.nourJoke2, l10n.nourJoke3, l10n.nourJoke4];
  }

  void say(String line, {MascotMood mood = MascotMood.happy, bool hop = false}) =>
      buddy.say(line, mood: mood, hop: hop);

  void play(Sfx sfx, {double volume = 0.7}) =>
      unawaited(ref.read(sfxServiceProvider).play(sfx, volume: volume));

  void onBuddyTap() {
    ref.read(hapticsProvider).light();
    play(Sfx.tap, volume: 0.5);
  }

  /// A refused submit: the card shakes, the doodles jump and Nour says [line].
  void stageFail(String line) {
    ref.read(hapticsProvider).wrong();
    cardShake.shake();
    doodles.startle();
    say(line, mood: MascotMood.oops);
  }

  /// Signed in: confetti on the root overlay keeps falling as the app opens behind it.
  void stageCelebrate(String line) {
    ConfettiBurst.show(context, count: 90, tier: ref.read(deviceTierProvider));
    ref.read(hapticsProvider).correct();
    play(Sfx.correct);
    doodles.cheer();
    say(line, mood: MascotMood.celebrate, hop: true);
  }

  @override
  void dispose() {
    buddy.dispose();
    cardShake.dispose();
    doodles.dispose();
    super.dispose();
  }
}

/// The auth form layout: trivia doodles behind, Nour and her bubble on top, and a paper card
/// she peeks over, holding [children]. The card shakes on [AuthStageReactions.stageFail].
class AuthStage extends StatelessWidget {
  const AuthStage({
    required this.buddy,
    required this.cardShake,
    required this.doodles,
    required this.children,
    super.key,
    this.jokes = const [],
    this.onBuddyTap,
    this.buddySize = 76,
  });

  final NourBuddyController buddy;
  final ShakeController cardShake;
  final DoodleController doodles;
  final List<Widget> children;
  final List<String> jokes;
  final VoidCallback? onBuddyTap;
  final double buddySize;

  /// Below this screen height (an iPhone SE) Nour and the card's padding shrink, so a
  /// form as long as sign-up still fits without scrolling.
  static const _shortHeight = 700.0;

  @override
  Widget build(BuildContext context) {
    final short = MediaQuery.sizeOf(context).height < _shortHeight;
    final nour = short ? math.min(buddySize, 60.0) : buddySize;
    // How far the card rises over Nour's feet, so she seems to sit behind it.
    final overlap = nour * 0.18;
    return LammaScaffold(
      appBar: const LammaAppBar(),
      ambient: true,
      body: Stack(
        children: [
          Positioned.fill(child: TriviaDoodles(controller: doodles)),
          SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(LammaSpace.xl, 0, LammaSpace.xl, LammaSpace.sm),
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: LammaSpace.sm),
                  child: NourBuddy(
                    controller: buddy,
                    size: nour,
                    jokes: jokes,
                    onTap: onBuddyTap,
                    heroTag: 'mascot',
                  ),
                ),
                Transform.translate(
                  offset: Offset(0, -overlap),
                  child: Shake(
                    controller: cardShake,
                    amplitude: 10,
                    child: GlowCard(
                      radius: LammaRadius.xl,
                      padding: EdgeInsets.symmetric(
                        horizontal: LammaSpace.xl,
                        vertical: short ? LammaSpace.md : LammaSpace.lg,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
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

/// A card's heading and an optional line under it.
class AuthCardTitle extends StatelessWidget {
  const AuthCardTitle({required this.title, super.key, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: LammaType.displayMd.copyWith(color: c.textPrimary),
          textAlign: TextAlign.center,
        ),
        if (subtitle != null) ...[
          const SizedBox(height: LammaSpace.sm),
          Text(
            subtitle!,
            style: LammaType.bodyMd.copyWith(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}
