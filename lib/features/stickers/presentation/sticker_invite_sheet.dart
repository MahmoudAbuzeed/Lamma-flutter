import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/recorder_sheet.dart';
import '../../../shared/widgets/widgets.dart';
import '../../rooms/data/room_controller.dart';
import '../../rooms/presentation/invite_friends_sheet.dart';
import '../data/sticker_pack_controller.dart';
import '../data/sticker_voice.dart';
import '../data/whatsapp_stickers.dart';
import '../domain/sticker_files.dart';
import '../domain/sticker_pack.dart';
import 'sticker_picture.dart';

/// Inviting to a room on WhatsApp with a sticker. WhatsApp lets no app put a sticker in a
/// chat, so there are two steps: the pack goes into WhatsApp once, then the link and code go
/// as a message and the player taps the sticker there. With no WhatsApp on the phone, the
/// link and code go through the system's share sheet.
Future<void> showStickerInviteSheet(BuildContext context, {required String roomId}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => StickerInviteBody(roomId: roomId),
  );
}

class StickerInviteBody extends ConsumerStatefulWidget {
  const StickerInviteBody({required this.roomId, super.key});

  final String roomId;

  @override
  ConsumerState<StickerInviteBody> createState() => _StickerInviteBodyState();
}

class _StickerInviteBodyState extends ConsumerState<StickerInviteBody> {
  /// The app's first sticker is the default.
  String _chosen = builtInStickers.first.id;
  int _plays = 0;
  Directory? _folder;
  WhatsAppState? _whatsApp;
  bool _busy = false;
  String? _problem;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Back from WhatsApp, where the player may have kept or removed the pack.
    _lifecycle = AppLifecycleListener(onShow: () => unawaited(_look()));
    unawaited(_look());
    unawaited(
      ref.read(stickerPackStoreProvider).folder().then((folder) {
        if (mounted) setState(() => _folder = folder);
      }),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    final state = await ref.read(whatsAppStickersProvider).state(StickerPack.packId);
    if (mounted) setState(() => _whatsApp = state);
  }

  /// Said inside the sheet: a toast would come up behind it.
  void _say(String problem) => setState(() => _problem = problem);

  void _play(Sticker sticker) {
    setState(() {
      _chosen = sticker.id;
      _plays++;
    });
    final folder = _folder;
    if (folder != null) unawaited(ref.read(stickerVoiceProvider).play(sticker, folder));
  }

  /// Runs one thing at a time, so a second tap cannot open a second picker.
  Future<void> _once(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await work();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addToWhatsApp(StickerPack pack) => _once(() async {
    final folder = _folder;
    if (folder == null) return;
    unawaited(ref.read(stickerVoiceProvider).stop());
    final result = await ref
        .read(whatsAppStickersProvider)
        .add(packId: pack.id, name: pack.name, folder: folder.path);
    if (result == StickerHandOff.opened) {
      await ref.read(prefsProvider).setStickerPackSent(pack.version);
    }
    await _look();
    if (mounted && result == StickerHandOff.failed) {
      _say(context.l10n.stickerAddFailed);
    }
  });

  Future<void> _send() => _once(() async {
    unawaited(ref.read(stickerVoiceProvider).stop());
    final code = ref.read(roomControllerProvider(widget.roomId)).state?.room.code;
    await shareRoomInvite(
      ref,
      widget.roomId,
      whatsapp: _whatsApp?.installed ?? false,
      codeLine: code == null ? null : context.l10n.inviteCodeLine(code),
    );
  });

  Future<void> _import() => _once(() async {
    final go = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _ImportSheet(),
    );
    if (go != true || !mounted) return;
    final l10n = context.l10n;
    final List<Uint8List> files;
    try {
      files = await ref.read(whatsAppStickersProvider).pickStickers();
    } on Exception {
      if (mounted) _say(l10n.errorGeneric);
      return;
    }
    if (files.isEmpty) return;
    final done = await ref.read(stickerPackControllerProvider.notifier).add(files);
    if (!mounted) return;
    final mine = ref.read(stickerPackControllerProvider).value?.stickers.last;
    if (done.added > 0 && mine != null && mine.mine) _play(mine);
    final problem = done.full
        ? l10n.stickerPackFull
        : switch (done.problem) {
            StickerProblem.tooBig => l10n.stickerTooBig,
            StickerProblem() => l10n.stickerNotOne,
            null => null,
          };
    if (problem != null) _say(problem);
  });

  Future<void> _sound(Sticker sticker) => _once(() async {
    final l10n = context.l10n;
    final record = await showModalBottomSheet<bool>(
      context: context,
      builder: (_) => const _SoundSheet(),
    );
    if (record == null || !mounted) return;
    unawaited(ref.read(stickerVoiceProvider).stop());
    try {
      final bytes = record
          ? await showRecorderSheet(
              context,
              maxDuration: const Duration(milliseconds: StickerLimits.maxMs - 500),
              prompt: l10n.stickerRecordHint,
              compressed: true,
            )
          : await ref.read(whatsAppStickersProvider).pickSound();
      if (bytes == null) return;
      await ref.read(stickerPackControllerProvider.notifier).setSound(sticker.id, bytes);
      final now = ref.read(stickerPackControllerProvider).value;
      final changed = now?.stickers.where((s) => s.id == sticker.id).firstOrNull;
      if (mounted && changed != null) _play(changed);
    } on Exception {
      if (mounted) _say(l10n.stickerBadSound);
    }
  });

  Future<void> _remove(Sticker sticker) => _once(() async {
    unawaited(ref.read(stickerVoiceProvider).stop());
    await ref.read(stickerPackControllerProvider.notifier).remove(sticker.id);
    if (mounted) setState(() => _chosen = builtInStickers.first.id);
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final pack = ref.watch(stickerPackControllerProvider).value;
    final folder = _folder;
    final stickers = pack?.stickers ?? builtInStickers;
    final chosen = stickers.firstWhere((s) => s.id == _chosen, orElse: () => stickers.first);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        LammaSpace.gutter,
        LammaSpace.sm,
        LammaSpace.gutter,
        LammaSpace.xl + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.stickerInviteTitle, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
          const SizedBox(height: LammaSpace.xs),
          Text(l10n.stickerInviteHint, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
          const SizedBox(height: LammaSpace.md),
          Center(
            child: _StickerTile(
              key: const ValueKey('sticker-preview'),
              size: math.min(220, MediaQuery.sizeOf(context).width * 0.55),
              radius: LammaRadius.lg,
              sticker: chosen,
              // The pack writes the files before it is shown.
              folder: pack == null ? null : folder,
              label: l10n.stickerNumber(stickers.indexOf(chosen) + 1),
              plays: _plays,
              onTap: () => _play(chosen),
            ),
          ),
          if (chosen.mine) ...[
            const SizedBox(height: LammaSpace.sm),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: LammaSpace.sm,
              runSpacing: LammaSpace.sm,
              children: [
                LammaButton(
                  label: chosen.sound == null ? l10n.stickerAddSound : l10n.stickerChangeSound,
                  icon: const Icon(LammaIcons.volume, size: LammaIconSize.md),
                  kind: LammaButtonKind.secondary,
                  size: LammaButtonSize.md,
                  expand: false,
                  onPressed: _busy ? null : () => _sound(chosen),
                ),
                LammaButton(
                  label: l10n.stickerRemove,
                  icon: const Icon(LammaIcons.delete, size: LammaIconSize.md),
                  kind: LammaButtonKind.ghost,
                  size: LammaButtonSize.md,
                  expand: false,
                  onPressed: _busy ? null : () => _remove(chosen),
                ),
              ],
            ),
          ],
          const SizedBox(height: LammaSpace.md),
          SizedBox(
            height: 72,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: stickers.length + 1,
              separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.sm),
              itemBuilder: (context, i) => i == stickers.length
                  ? _AddTile(onTap: _import)
                  : _StickerTile(
                      key: ValueKey('sticker-${stickers[i].id}'),
                      size: 72,
                      radius: LammaRadius.md,
                      sticker: stickers[i],
                      folder: pack == null ? null : folder,
                      label: l10n.stickerNumber(i + 1),
                      selected: stickers[i].id == chosen.id,
                      onTap: () => _play(stickers[i]),
                    ),
            ),
          ),
          if (_problem case final problem?) ...[
            const SizedBox(height: LammaSpace.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                problem,
                textAlign: TextAlign.center,
                style: LammaType.bodyMd.copyWith(color: c.wrong),
              ),
            ),
          ],
          const SizedBox(height: LammaSpace.lg),
          if (pack != null && folder != null) ..._steps(pack),
        ],
      ),
    );
  }

  List<Widget> _steps(StickerPack pack) {
    final l10n = context.l10n;
    final whatsApp = _whatsApp;
    if (whatsApp == null) return const [];
    if (!whatsApp.installed) {
      return [
        _Note(l10n.stickerNoWhatsapp),
        const SizedBox(height: LammaSpace.md),
        LammaButton(
          label: l10n.stickerSendInvite,
          icon: const Icon(LammaIcons.share),
          onPressed: _busy ? null : _send,
        ),
      ];
    }
    final has = whatsApp.added ?? ref.read(prefsProvider).stickerPackSent == pack.version;
    return [
      if (!has) ...[
        LammaButton(
          label: l10n.stickerAddToWhatsapp,
          icon: const Icon(LammaIcons.whatsapp),
          onPressed: _busy ? null : () => _addToWhatsApp(pack),
        ),
        const SizedBox(height: LammaSpace.xs),
        _Note(l10n.stickerAddOnce),
        const SizedBox(height: LammaSpace.lg),
      ],
      LammaButton(
        label: l10n.stickerSendInvite,
        icon: const Icon(LammaIcons.send),
        kind: has ? LammaButtonKind.primary : LammaButtonKind.secondary,
        onPressed: _busy ? null : _send,
      ),
      const SizedBox(height: LammaSpace.xs),
      _Note(l10n.stickerThenSend),
      if (has && whatsApp.added == null) ...[
        const SizedBox(height: LammaSpace.sm),
        LammaButton(
          label: l10n.stickerAddAgain,
          kind: LammaButtonKind.ghost,
          size: LammaButtonSize.md,
          onPressed: _busy ? null : () => _addToWhatsApp(pack),
        ),
      ],
    ];
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: LammaType.bodyMd.copyWith(color: context.colors.textSecondary),
  );
}

/// A sticker with a small speaker when it has a sound, as WhatsApp marks its own.
class _StickerTile extends StatelessWidget {
  const _StickerTile({
    required this.size,
    required this.radius,
    required this.sticker,
    required this.folder,
    required this.label,
    required this.onTap,
    super.key,
    this.plays = 0,
    this.selected = false,
  });

  final double size;
  final double radius;
  final Sticker sticker;
  final Directory? folder;
  final String label;
  final int plays;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final corner = radius + context.feel.radiusBoost;
    final small = size < 100;
    return Squishy(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        width: size,
        height: size,
        foregroundDecoration: ShapeDecoration(
          shape: LammaShape.squircle(
            corner,
            side: BorderSide(
              color: selected ? c.saffron : c.hairline,
              width: selected ? 3 : 1,
              strokeAlign: BorderSide.strokeAlignInside,
            ),
          ),
        ),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: LammaShape.squircle(corner)),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (folder == null)
                ColoredBox(color: c.surfaceRaised)
              else
                StickerPicture(file: File('${folder!.path}/${sticker.image}'), plays: plays),
              if (sticker.sound != null)
                PositionedDirectional(
                  end: LammaSpace.xs,
                  bottom: LammaSpace.xs,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
                    child: Padding(
                      padding: EdgeInsets.all(small ? 3 : LammaSpace.xs + 2),
                      child: Icon(
                        LammaIcons.volume,
                        size: small ? LammaIconSize.xs : LammaIconSize.md,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Squishy(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 96),
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md),
        decoration: ShapeDecoration(
          color: c.surfaceRaised,
          shape: LammaShape.squircle(
            LammaRadius.md + context.feel.radiusBoost,
            side: BorderSide(color: c.outlineStrong),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(LammaIcons.add, size: LammaIconSize.lg, color: c.saffronText),
            Text(
              context.l10n.stickerAddYours,
              style: LammaType.labelMd.copyWith(color: c.textPrimary),
              maxLines: 1,
            ),
          ],
        ),
      ),
    );
  }
}

/// Says where the files are before the picker opens: the two phones differ, and neither
/// WhatsApp hands its stickers to another app.
class _ImportSheet extends StatelessWidget {
  const _ImportSheet();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final style = LammaType.bodyLg.copyWith(color: c.textSecondary);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          LammaSpace.xl,
          LammaSpace.sm,
          LammaSpace.xl,
          LammaSpace.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.stickerImportTitle,
              style: LammaType.displaySm.copyWith(color: c.textPrimary),
            ),
            const SizedBox(height: LammaSpace.sm),
            Text(
              defaultTargetPlatform == TargetPlatform.iOS
                  ? l10n.stickerImportIphone
                  : l10n.stickerImportAndroid,
              style: style,
            ),
            const SizedBox(height: LammaSpace.sm),
            Text(l10n.stickerImportSound, style: style),
            const SizedBox(height: LammaSpace.lg),
            LammaButton(
              label: l10n.stickerPickFiles,
              icon: const Icon(LammaIcons.sticker),
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: LammaSpace.sm),
            LammaButton(
              label: l10n.cancel,
              kind: LammaButtonKind.ghost,
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pops true to record, false to pick a file.
class _SoundSheet extends StatelessWidget {
  const _SoundSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          LammaSpace.gutter,
          LammaSpace.sm,
          LammaSpace.gutter,
          LammaSpace.xl,
        ),
        child: RowGroup(
          children: [
            LammaListRow(
              icon: LammaIcons.mic,
              title: l10n.stickerRecordSound,
              subtitle: l10n.stickerRecordHint,
              onTap: () => Navigator.pop(context, true),
            ),
            LammaListRow(
              icon: LammaIcons.waveform,
              title: l10n.stickerPickSound,
              onTap: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    );
  }
}
