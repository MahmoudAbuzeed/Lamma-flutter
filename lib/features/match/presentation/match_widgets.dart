import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/media/media_url.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/match_controller.dart';
import '../domain/match_models.dart';

void showToastShort(BuildContext context, String text) {
  ScaffoldMessenger.maybeOf(context)
    ?..clearSnackBars()
    ..showSnackBar(SnackBar(content: EmojiText(text), duration: const Duration(milliseconds: 900)));
}

/// Host: asks, then stops the match for everyone (`match:end`). Every match
/// screen closes back to the lobby on the ABORTED that follows.
Future<void> confirmEndGame(BuildContext context, WidgetRef ref, String matchId) async {
  final l10n = context.l10n;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.endGameConfirm),
      content: Text(l10n.endGameBody),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: TextButton.styleFrom(foregroundColor: ctx.colors.wrong),
          child: Text(l10n.endGame),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final err = await ref.read(matchControllerProvider(matchId).notifier).endGame();
  if (err != null && context.mounted) {
    showToastShort(context, err.message.isEmpty ? err.code : err.message);
  }
}

/// What a live match sounds like, whatever it looks like: a cue when the phase
/// changes, confetti at the podium, and the AI host's voiced lines.
class MatchSoundtrack extends ConsumerStatefulWidget {
  const MatchSoundtrack({required this.matchId, required this.child, super.key});

  final String matchId;
  final Widget child;

  @override
  ConsumerState<MatchSoundtrack> createState() => _MatchSoundtrackState();
}

class _MatchSoundtrackState extends ConsumerState<MatchSoundtrack> {
  final _voice = AudioPlayer();
  int _spokenSeq = 0;
  MatchPhase? _lastPhase;

  @override
  void dispose() {
    _voice.dispose();
    super.dispose();
  }

  void _onPhase(MatchPhase phase, {required bool party}) {
    if (phase == _lastPhase) return;
    _lastPhase = phase;
    final sfx = ref.read(sfxServiceProvider);
    switch (phase) {
      case MatchPhase.question:
        sfx.play(Sfx.go, volume: 0.5);
      // A party holds a beat of suspense first; its judge view plays the
      // sound when the answer appears.
      case MatchPhase.reveal when !(party && context.motion.decor):
        sfx.play(Sfx.reveal);
      case MatchPhase.finaleVote:
        sfx.play(Sfx.hint);
      case MatchPhase.finaleWager:
        sfx.play(Sfx.coin);
      case MatchPhase.podium:
        sfx.play(Sfx.podium);
        ref.read(hapticsProvider).heavy();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) ConfettiBurst.show(context);
        });
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final (phase, lineSeq, audioUrl, party) = ref.watch(
      matchControllerProvider(widget.matchId)
          .select((s) => (s.phaseKind, s.hostLineSeq, s.hostLine?.audioUrl, s.isParty)),
    );
    _onPhase(phase, party: party);
    if (audioUrl != null && lineSeq != _spokenSeq) {
      _spokenSeq = lineSeq;
      _voice.setUrl(resolveMediaUrl(audioUrl)!).then((_) => _voice.play()).catchError((_) {});
    }
    return widget.child;
  }
}

/// Speech bubble anchored to Nour for the AI host lines.
class HostBubble extends StatelessWidget {
  const HostBubble({required this.text, required this.mood, super.key, this.direction});

  final String text;
  final MascotMood mood;

  /// The direction of the line itself: the server writes it in the game's
  /// language, which need not be the app's.
  final TextDirection? direction;

  /// Nour's face for a host line's `mood`.
  static MascotMood moodOf(String? wire) => switch (wire) {
    'correct' || 'streak' || 'podium' => MascotMood.celebrate,
    'wrong' || 'last_place' => MascotMood.sad,
    'nobody' => MascotMood.thinking,
    _ => MascotMood.happy,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return PopIn(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Mascot(size: 44, mood: mood),
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: LammaSpace.md,
                vertical: LammaSpace.sm,
              ),
              decoration: ShapeDecoration(
                color: c.surfaceRaised,
                shape: LammaShape.squircle(LammaRadius.md, side: BorderSide(color: c.outline)),
              ),
              child: Text(
                text,
                style: LammaType.bodyMd.copyWith(color: c.textPrimary),
                textDirection: direction,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One award of the podium: its picture, what it is for and who took it.
class MatchAwardRow extends StatelessWidget {
  const MatchAwardRow({required this.award, super.key});

  final MatchAward award;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.md),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: c.surfaceGlass,
              shape: LammaShape.squircle(LammaRadius.sm),
            ),
            child: LammaEmoji(award.emoji, size: LammaIconSize.xl),
          ),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  award.key.replaceAll('_', ' '),
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  award.name,
                  style: LammaType.labelMd.copyWith(color: c.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (award.value != null) ...[
            const SizedBox(width: LammaSpace.sm),
            Text(
              '${award.value}',
              style: LammaType.statMd.copyWith(color: c.textSecondary),
              textDirection: TextDirection.ltr,
            ),
          ],
        ],
      ),
    );
  }
}
