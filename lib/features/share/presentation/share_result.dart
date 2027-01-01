import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../aflam/presentation/aflam_match_view.dart' show aflamTeamLabel;
import '../../games/domain/game.dart';
import '../../games/presentation/game_look.dart';
import '../../match/data/match_controller.dart';
import '../../match/domain/team_play.dart';
import '../../match/presentation/party/party_format.dart';
import '../../occasions/presentation/occasion_look.dart';
import '../../quiz/domain/mode.dart';
import '../../rooms/data/room_controller.dart';
import '../../rooms/presentation/team_look.dart';
import 'result_card.dart';

/// Hands a picture and its words to the phone's share sheet; a test puts its own here.
typedef PictureSharer = Future<void> Function(Uint8List png, String text, Rect? from);

final pictureSharerProvider = Provider<PictureSharer>(
  (_) => (png, text, from) async {
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        files: [XFile.fromData(png, mimeType: 'image/png')],
        fileNameOverrides: const ['lamma.png'],
        // An iPad hangs the sheet from a point and refuses to open without one.
        sharePositionOrigin: from,
      ),
    );
  },
);

/// Under a finished game: a picture of how it ended, to send to whoever missed it.
class ShareResultButton extends StatelessWidget {
  const ShareResultButton({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Center(
    child: LammaButton(
      label: context.l10n.shareResult,
      icon: const Icon(LammaIcons.share),
      kind: LammaButtonKind.secondary,
      size: LammaButtonSize.md,
      expand: false,
      onPressed: onPressed,
    ),
  );
}

/// [ShareResultButton] for a match that is over, whatever it was.
class ShareMatchButton extends ConsumerWidget {
  const ShareMatchButton({required this.matchId, required this.roomId, super.key});

  final String matchId;
  final String? roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ShareResultButton(
    onPressed: () {
      final share = shareOfMatch(
        context,
        ref,
        ref.read(matchControllerProvider(matchId)),
        roomId: roomId,
      );
      final room = roomId;
      unawaited(
        showShareResult(
          context,
          share: share,
          // The way into the room, for who was not there; the picture goes without it if the
          // server does not give one.
          link: room == null ? null : () => roomInviteLink(ref, room),
        ),
      );
    },
  );
}

/// The link into [roomId]: the one already made while it is good, else a new one.
Future<String?> roomInviteLink(WidgetRef ref, String roomId) async {
  final have = ref.read(roomControllerProvider(roomId)).invite;
  final fresh = have?.expiresAt?.isAfter(DateTime.now()) ?? true;
  if (have != null && fresh) return have.link;
  return (await ref.read(roomControllerProvider(roomId).notifier).createInvite())?.link;
}

/// What the picture of [m] says: the sides of a game of two, else the players by score.
ResultShare shareOfMatch(BuildContext context, WidgetRef ref, LiveMatchState m, {String? roomId}) {
  final l10n = context.l10n;
  final started = m.started;
  final title = started == null || started.quizTitle.isEmpty
      ? (started?.modeName ?? '')
      : started.quizTitle;
  final emoji = Mode(
    id: started?.modeSlug ?? '',
    slug: started?.modeSlug ?? '',
    name: started?.modeName ?? '',
    rules: started?.rules ?? const {},
  ).emoji;
  final day = roomId == null ? null : ref.read(roomControllerProvider(roomId)).state?.occasion;
  final occasion = day == null || day.name.isEmpty
      ? null
      : (emoji: day.occasion.emoji, line: day.occasion.line(l10n, day.name));
  if (m.aflam case final game?) {
    return SidesShare(
      title: l10n.aflamTitle,
      emoji: '🎬',
      winner: game.winnerTeam,
      sides: [
        for (final team in const [0, 1])
          (name: aflamTeamLabel(context, ref, roomId, team), score: game.scoreOf(team)),
      ],
    );
  }
  if (m.teamPlay case final play?) {
    return SidesShare(
      title: title,
      emoji: emoji,
      occasion: occasion,
      winner: play.leader,
      sides: [
        for (final team in teamSides)
          (name: teamLabel(l10n, team, custom: play.row(team)?.name), score: play.scoreOf(team)),
      ],
    );
  }
  // A game with no quiz goes by its own name.
  final game = m.isBoard ? GameKey.of(started?.modeSlug) : null;
  final order = ranked(m.podium?.standings ?? m.standings);
  return RanksShare(
    title: game?.title(l10n) ?? title,
    emoji: game?.emoji ?? emoji,
    occasion: occasion,
    rows: [
      for (final s in order.take(ResultShare.maxRows))
        (place: placeOf(order, s), name: s.name, score: s.score),
    ],
  );
}

/// The picture as it will be sent, with the one button that sends it. [words] go with the link
/// in place of the picture's own, and [send] is on the button.
Future<void> showShareResult(
  BuildContext context, {
  required ResultShare share,
  Future<String?> Function()? link,
  String? words,
  String? send,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _ShareSheet(share: share, link: link, words: words, send: send),
);

class _ShareSheet extends ConsumerStatefulWidget {
  const _ShareSheet({required this.share, required this.link, this.words, this.send});

  final ResultShare share;
  final Future<String?> Function()? link;
  final String? words;
  final String? send;

  @override
  ConsumerState<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends ConsumerState<_ShareSheet> {
  final _card = GlobalKey();
  bool _busy = false;

  Future<void> _send() async {
    setState(() => _busy = true);
    final l10n = context.l10n;
    final button = context.findRenderObject() as RenderBox?;
    final from = button == null ? null : button.localToGlobal(Offset.zero) & button.size;
    try {
      final boundary = _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final link = await widget.link?.call();
      final words =
          widget.words ?? (widget.share.isDare ? l10n.shareCardDare : l10n.shareCardInvite);
      ref.read(analyticsProvider).track('result_share', props: {'kind': _kind});
      await ref.read(pictureSharerProvider)(
        bytes!.buffer.asUint8List(),
        link == null ? words : '$words\n$link',
        from,
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _kind => switch (widget.share) {
    RanksShare() => 'ranks',
    SidesShare() => 'sides',
    SoloShare() => 'solo',
    RiddlesShare() => 'riddles',
    BoardShare() => 'board',
  };

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: FittedBox(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(LammaRadius.lg),
                  child: RepaintBoundary(
                    key: _card,
                    child: ResultCard(share: widget.share),
                  ),
                ),
              ),
            ),
            const SizedBox(height: LammaSpace.lg),
            LammaButton(
              label: widget.send ?? context.l10n.shareResult,
              icon: const Icon(LammaIcons.share),
              onPressed: _busy ? null : _send,
            ),
          ],
        ),
      ),
    );
  }
}
