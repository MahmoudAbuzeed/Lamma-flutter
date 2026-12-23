import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../social/data/social_repository.dart';
import '../../social/domain/social_models.dart';

/// The party side's lit pane: hosting a party, the one thing this side is for. It is drawn
/// in the frame of the solo side's dose, in ruby, with Nour cheering; friends who are online
/// now show on it, and the button names the first step.
class PartyHero extends ConsumerWidget {
  const PartyHero({required this.onHost, super.key});

  final VoidCallback onHost;

  static const PaneHue hue = PaneHue.ruby;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final pane = context.pane(hue);
    // A guest has no friends list to ask for.
    final isGuest = ref.watch(authControllerProvider.select((s) => s.isGuest));
    final online = isGuest
        ? const <Friend>[]
        : [
            for (final f in ref.watch(friendsProvider).value ?? const <Friend>[])
              if (f.online) f,
          ];
    return HeroPane(
      hue: hue,
      mood: MascotMood.cheer,
      onTap: onHost,
      title: l10n.hostParty,
      children: [
        Text(l10n.hostPartyBody, style: LammaType.labelLg.copyWith(color: pane.onMuted)),
        if (online.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.md),
          _OnlineFriends(friends: online),
        ],
        const SizedBox(height: LammaSpace.lg),
        LammaButton(
          label: l10n.hostPartyCta,
          kind: LammaButtonKind.accent,
          size: LammaButtonSize.md,
          expand: false,
          icon: const Icon(LammaIcons.confetti),
          onPressed: onHost,
        ),
      ],
    );
  }
}

/// Who could join a party right now: up to three faces and the count.
class _OnlineFriends extends StatelessWidget {
  const _OnlineFriends({required this.friends});

  final List<Friend> friends;

  static const double _face = 28;
  static const double _step = 22;
  static const int _most = 3;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(PartyHero.hue);
    final faces = friends.take(_most).toList();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: SizedBox(
            width: _face + _step * (faces.length - 1),
            height: _face,
            child: Stack(
              children: [
                for (final (i, f) in faces.indexed)
                  PositionedDirectional(
                    start: i * _step,
                    child: PopIn(
                      key: ValueKey(f.id),
                      delay: Motion.stagger(i, step: Motion.staggerItem * 2),
                      // A rim in the pane's own colour cuts each face out of the one before.
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(shape: BoxShape.circle, color: pane.top),
                        child: UserAvatar(name: f.name, imageUrl: f.avatarUrl, size: _face - 4),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: LammaSpace.sm),
        Flexible(
          child: Text(
            context.l10n.friendsOnline(friends.length),
            style: LammaType.labelMd.copyWith(color: pane.on),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
