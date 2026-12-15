import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../call/data/call_controller.dart';
import '../../match/data/match_controller.dart';
import '../../match/presentation/match_widgets.dart';
import '../../match/presentation/party/party_parts.dart' show SecondsLeft;
import '../../rooms/presentation/party_options.dart';
import '../domain/aflam_models.dart';
import 'aflam_format.dart';
import 'aflam_match_view.dart';

/// AFLAM_PICK: the side that names the title chooses it; everyone else waits
/// and learns who goes on stage.
class AflamPickView extends ConsumerWidget {
  const AflamPickView({required this.matchId, required this.roomId, super.key});

  final String matchId;
  final String? roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final v = ref.watch(
      matchControllerProvider(matchId).select(
        (s) => (
          part: s.aflamPart,
          actor: s.standingOf(s.aflam?.actorUserId ?? '')?.name ?? '',
          pickingTeam: s.aflam?.pickingTeam,
          endsAt: s.phase.endsAt,
        ),
      ),
    );
    if (v.part == AflamPart.picker) return _Picker(matchId: matchId, actor: v.actor);
    final pickers = v.pickingTeam;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(LammaSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Mascot(
              size: 100,
              mood: v.part == AflamPart.actor ? MascotMood.wow : MascotMood.thinking,
            ),
            const SizedBox(height: LammaSpace.md),
            Text(
              switch (v.part) {
                AflamPart.actor => l10n.aflamActorPickWait,
                AflamPart.guesser => l10n.aflamTeamPickWait(v.actor),
                _ => l10n.aflamWatcherPickWait(
                  pickers == null ? '' : aflamTeamLabel(context, ref, roomId, pickers),
                  v.actor,
                ),
              },
              style: LammaType.titleLg.copyWith(color: c.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.md),
            SecondsLeft(
              deadline: aflamLocalTime(ref, v.endsAt),
              style: LammaType.displayLg.copyWith(color: c.saffronText),
            ),
            if (v.part == AflamPart.actor && roomId != null) ...[
              const SizedBox(height: LammaSpace.lg),
              ActorCameraPrompt(roomId: roomId!),
            ],
          ],
        ),
      ),
    );
  }
}

/// The player about to act, or acting, with no camera on: nobody can see them.
/// Renders nothing while the camera is on or the call cannot carry one.
class ActorCameraPrompt extends ConsumerWidget {
  const ActorCameraPrompt({required this.roomId, super.key, this.onDark = false});

  final String roomId;

  /// Drawn over the dark stage instead of the page.
  final bool onDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final call = ref.watch(
      callControllerProvider(roomId).select((s) => (s.status, s.camOn, s.videoAllowed)),
    );
    final connected = call.$1 == CallStatus.connected;
    if (call.$1 == CallStatus.unavailable || (connected && (call.$2 || !call.$3))) {
      return const SizedBox.shrink();
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.aflamCameraOffActor,
          style: LammaType.bodyMd.copyWith(color: onDark ? LammaPanes.cream : c.textSecondary),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: LammaSpace.sm),
        LammaButton(
          label: connected ? l10n.aflamCameraOn : l10n.aflamCameraJoin,
          icon: const Icon(LammaIcons.video),
          kind: LammaButtonKind.accent,
          size: LammaButtonSize.md,
          expand: false,
          loading: call.$1 == CallStatus.connecting,
          onPressed: () => ref.read(callControllerProvider(roomId).notifier).ensureCamera(),
        ),
      ],
    );
  }
}

/// The titles on offer, six others, or one of the side's own.
class _Picker extends ConsumerStatefulWidget {
  const _Picker({required this.matchId, required this.actor});

  final String matchId;
  final String actor;

  @override
  ConsumerState<_Picker> createState() => _PickerState();
}

class _PickerState extends ConsumerState<_Picker> {
  bool _busy = false;

  MatchController get _match => ref.read(matchControllerProvider(widget.matchId).notifier);

  /// Says why a pick did not stand. `picked` and `late` need no words: the
  /// next phase is the answer.
  void _report(String status, String? reason) {
    final l10n = context.l10n;
    final text = switch ((status, reason)) {
      ('taken', _) => l10n.aflamTitleTaken,
      ('refused', 'length') => l10n.aflamTitleRefusedLength,
      ('refused', _) => l10n.aflamTitleRefusedPolicy,
      ('picked' || 'late' || 'not_picker', _) => null,
      _ => l10n.errorGeneric,
    };
    if (text != null) showToastShort(context, text);
  }

  Future<void> _pick({String? titleId, String? title, String? kind, String? origin}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ack = await _match.aflamPick(titleId: titleId, title: title, kind: kind, origin: origin);
    if (!mounted) return;
    setState(() => _busy = false);
    _report(ack.status, ack.reason);
  }

  Future<void> _others() async {
    if (_busy) return;
    setState(() => _busy = true);
    await _match.aflamSuggest();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _writeOwn() async {
    final own = await showModalBottomSheet<({String title, String kind, String? origin})>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _OwnTitleSheet(),
    );
    if (own != null && mounted) {
      await _pick(title: own.title, kind: own.kind, origin: own.origin);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final v = ref.watch(
      matchControllerProvider(widget.matchId).select(
        (s) => (
          titles: s.aflam?.suggestions ?? const <AflamTitle>[],
          left: s.aflam?.reshufflesLeft ?? 0,
          endsAt: s.phase.endsAt,
        ),
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.aflamPickTitle(widget.actor),
                style: LammaType.titleLg.copyWith(color: c.textPrimary),
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            SecondsLeft(
              deadline: aflamLocalTime(ref, v.endsAt),
              style: LammaType.displaySm.copyWith(color: c.saffronText),
            ),
          ],
        ),
        const SizedBox(height: LammaSpace.xs),
        Text(l10n.aflamPickHint, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
        const SizedBox(height: LammaSpace.md),
        if (v.titles.isEmpty)
          const Padding(
            padding: EdgeInsets.all(LammaSpace.xl),
            child: Center(child: CircularProgressIndicator()),
          ),
        for (final (i, t) in v.titles.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: LammaSpace.sm),
            child: StaggerIn(
              index: i,
              child: _TitleCard(
                title: t,
                onTap: _busy ? null : () => _pick(titleId: t.id),
              ),
            ),
          ),
        const SizedBox(height: LammaSpace.sm),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: LammaSpace.sm,
          runSpacing: LammaSpace.sm,
          children: [
            LammaButton(
              label: l10n.aflamOtherTitles(v.left),
              icon: const Icon(LammaIcons.shuffle),
              kind: LammaButtonKind.secondary,
              size: LammaButtonSize.md,
              expand: false,
              onPressed: _busy || v.left <= 0 ? null : _others,
            ),
            LammaButton(
              label: l10n.aflamWriteOwn,
              icon: const Icon(LammaIcons.edit),
              kind: LammaButtonKind.secondary,
              size: LammaButtonSize.md,
              expand: false,
              onPressed: _busy ? null : _writeOwn,
            ),
          ],
        ),
      ],
    );
  }
}

/// One title on offer: what it is, and a tap sends it to the actor.
class _TitleCard extends StatelessWidget {
  const _TitleCard({required this.title, required this.onTap});

  final AflamTitle title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.md),
      onTap: onTap,
      child: Row(
        children: [
          LammaEmoji(aflamKindEmoji(title.kind), size: LammaIconSize.xl),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title.title, style: LammaType.titleLg.copyWith(color: c.textPrimary)),
                Text(
                  aflamKindLine(l10n, title.kind, title.origin),
                  style: LammaType.labelMd.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
          Icon(LammaIcons.send, size: LammaIconSize.md, color: c.textMuted),
        ],
      ),
    );
  }
}

/// A title of the side's own, with what it is, so the guessers get their hint.
class _OwnTitleSheet extends StatefulWidget {
  const _OwnTitleSheet();

  @override
  State<_OwnTitleSheet> createState() => _OwnTitleSheetState();
}

class _OwnTitleSheetState extends State<_OwnTitleSheet> {
  final _text = TextEditingController();
  String _kind = 'film';
  String? _origin;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    final title = _text.text.trim();
    if (title.length < 2) return;
    Navigator.pop(context, (title: title, kind: _kind, origin: _origin));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          LammaSpace.gutter,
          LammaSpace.gutter,
          LammaSpace.gutter,
          LammaSpace.gutter + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.aflamWriteOwn,
                style: LammaType.displaySm.copyWith(color: context.colors.textPrimary),
              ),
              const SizedBox(height: LammaSpace.md),
              LammaTextField(
                label: l10n.aflamOwnTitleLabel,
                controller: _text,
                autofocus: true,
                maxLength: 60,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _send(),
              ),
              const SizedBox(height: LammaSpace.md),
              PartySegments<String>(
                values: const ['film', 'play', 'series'],
                selected: _kind,
                label: (k) => aflamKindLabel(l10n, k),
                onChanged: (k) => setState(() => _kind = k),
              ),
              const SizedBox(height: LammaSpace.sm),
              PartySegments<String>(
                values: const ['arab', 'foreign'],
                selected: _origin ?? '',
                label: (o) => aflamOriginLabel(l10n, o) ?? o,
                onChanged: (o) => setState(() => _origin = o),
              ),
              const SizedBox(height: LammaSpace.lg),
              ListenableBuilder(
                listenable: _text,
                builder: (context, _) => LammaButton(
                  label: l10n.aflamOwnTitleSend,
                  icon: const Icon(LammaIcons.send),
                  onPressed: _text.text.trim().length < 2 ? null : _send,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
