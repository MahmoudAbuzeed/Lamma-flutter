import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/moderation_repository.dart';
import '../domain/moderation_models.dart';

/// The longest reasons the server takes for a warning and for a block.
const int warnReasonMax = 500;
const int blockReasonMax = 300;

/// A moderator's view of one player: the block, the warnings so far, and Warn, Block or
/// Unblock. [roomId] is the room it happened in, kept with the warning or the block.
/// Calls [onChanged] after an action went through.
Future<void> showModerateSheet(
  BuildContext context, {
  required String userId,
  required String name,
  String? avatarUrl,
  String? roomId,
  VoidCallback? onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ModerateSheet(
      userId: userId,
      name: name,
      avatarUrl: avatarUrl,
      roomId: roomId,
      onChanged: onChanged,
    ),
  );
}

class _ModerateSheet extends ConsumerStatefulWidget {
  const _ModerateSheet({
    required this.userId,
    required this.name,
    this.avatarUrl,
    this.roomId,
    this.onChanged,
  });

  final String userId;
  final String name;
  final String? avatarUrl;
  final String? roomId;
  final VoidCallback? onChanged;

  @override
  ConsumerState<_ModerateSheet> createState() => _ModerateSheetState();
}

class _ModerateSheetState extends ConsumerState<_ModerateSheet> {
  bool _busy = false;

  ModerationRepository get _repo => ref.read(moderationRepositoryProvider);

  Future<void> _run(Future<String?> Function() action) async {
    setState(() => _busy = true);
    try {
      final done = await action();
      if (done == null) return;
      ref.invalidate(moderationCardProvider(widget.userId));
      widget.onChanged?.call();
      if (mounted) showToast(context, done);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _warn(ModerationCard card) => _run(() async {
    final l10n = context.l10n;
    final choice = await showReasonDialog(
      context,
      title: l10n.modWarnTitle(widget.name),
      body: card.warningCount == 0 ? l10n.modWarnFirst : l10n.modWarnedBefore(card.warningCount),
      action: l10n.modSendWarning,
      maxLength: warnReasonMax,
      phrases: modPhrases(l10n),
      blockInstead: card.warningCount > 0,
    );
    if (choice == null || !mounted) return null;
    if (choice.blockInstead) {
      await _block(card);
      return null;
    }
    final count = await _repo.warn(widget.userId, choice.reason, roomId: widget.roomId);
    return l10n.modWarningSent(count);
  });

  Future<void> _block(ModerationCard card) => _run(() async {
    final l10n = context.l10n;
    final choice = await showReasonDialog(
      context,
      title: l10n.modBlockTitle(widget.name),
      body: l10n.modBlockEffects,
      action: l10n.modBlock,
      maxLength: blockReasonMax,
      phrases: modPhrases(l10n),
      danger: true,
    );
    if (choice == null || !mounted) return null;
    await _repo.ban(widget.userId, choice.reason, roomId: widget.roomId);
    return l10n.modBlocked(widget.name);
  });

  Future<void> _unblock() => _run(() async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.modUnblockTitle(widget.name)),
        content: Text(l10n.modUnblockBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.modUnblock)),
        ],
      ),
    );
    if (ok != true) return null;
    await _repo.unban(widget.userId);
    return l10n.modUnblocked(widget.name);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final card = ref.watch(moderationCardProvider(widget.userId));
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                UserAvatar(name: widget.name, imageUrl: widget.avatarUrl, size: 44),
                const SizedBox(width: LammaSpace.md),
                Expanded(
                  child: Text(
                    widget.name,
                    style: LammaType.titleLg.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: LammaSpace.md),
            switch (card) {
              AsyncData(:final value) => _body(value),
              AsyncError(:final error) => Text(
                describeError(context, error),
                style: LammaType.bodyMd.copyWith(color: c.wrong),
              ),
              _ => const Padding(
                padding: EdgeInsets.all(LammaSpace.xl),
                child: Center(child: CircularProgressIndicator()),
              ),
            },
            if (card case AsyncData(:final value)) ...[
              const SizedBox(height: LammaSpace.lg),
              if (value.isProtected)
                Text(
                  l10n.modProtected,
                  style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                  textAlign: TextAlign.center,
                )
              else if (value.isBanned)
                LammaButton(
                  key: const ValueKey('mod-unblock'),
                  label: l10n.modUnblock,
                  kind: LammaButtonKind.secondary,
                  loading: _busy,
                  onPressed: _busy ? null : _unblock,
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: LammaButton(
                        key: const ValueKey('mod-warn'),
                        label: l10n.modWarn,
                        kind: LammaButtonKind.secondary,
                        onPressed: _busy ? null : () => _warn(value),
                      ),
                    ),
                    const SizedBox(width: LammaSpace.sm),
                    Expanded(
                      child: LammaButton(
                        key: const ValueKey('mod-block'),
                        label: l10n.modBlock,
                        kind: LammaButtonKind.danger,
                        onPressed: _busy ? null : () => _block(value),
                      ),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _body(ModerationCard card) {
    final l10n = context.l10n;
    final c = context.colors;
    final date = MaterialLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (card.isBanned)
          Container(
            padding: const EdgeInsets.all(LammaSpace.md),
            decoration: ShapeDecoration(
              color: c.wrongSoft,
              shape: LammaShape.squircle(LammaRadius.md),
            ),
            child: Text(
              [
                l10n.modBlockedSince(
                  card.bannedAt == null ? '' : date.formatMediumDate(card.bannedAt!.toLocal()),
                ),
                if (card.banReason?.trim().isNotEmpty ?? false) card.banReason!.trim(),
              ].join('\n'),
              style: LammaType.bodyMd.copyWith(color: c.textPrimary),
            ),
          ),
        if (card.isBanned) const SizedBox(height: LammaSpace.sm),
        Text(
          l10n.modWarningCount(card.warningCount),
          style: LammaType.labelLg.copyWith(color: c.textSecondary),
        ),
        for (final w in card.warnings.take(3))
          Padding(
            padding: const EdgeInsets.only(top: LammaSpace.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(LammaIcons.warning, size: LammaIconSize.sm, color: c.timerWarn),
                const SizedBox(width: LammaSpace.sm),
                Expanded(
                  child: Text(
                    w.reason,
                    style: LammaType.bodyMd.copyWith(color: c.textPrimary),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (w.createdAt != null) ...[
                  const SizedBox(width: LammaSpace.sm),
                  Text(
                    date.formatShortDate(w.createdAt!.toLocal()),
                    style: LammaType.labelMd.copyWith(color: c.textMuted),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// Ready-made reasons a moderator can start from, in the moderator's language.
List<String> modPhrases(L10n l10n) => [
  l10n.modPhraseAbuse,
  l10n.modPhraseHarass,
  l10n.modPhraseCamera,
  l10n.modPhraseSpam,
  l10n.modPhraseCheat,
];

/// What the reason dialog returns: the text, or that the moderator chose to block instead.
typedef ReasonChoice = ({String reason, bool blockInstead});

/// Asks for a reason (two characters at least), with ready-made phrases to start from.
Future<ReasonChoice?> showReasonDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
  required int maxLength,
  List<String> phrases = const [],
  bool blockInstead = false,
  bool danger = false,
}) {
  return showDialog<ReasonChoice>(
    context: context,
    builder: (_) => _ReasonDialog(
      title: title,
      body: body,
      action: action,
      maxLength: maxLength,
      phrases: phrases,
      blockInstead: blockInstead,
      danger: danger,
    ),
  );
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.body,
    required this.action,
    required this.maxLength,
    required this.phrases,
    required this.blockInstead,
    required this.danger,
  });

  final String title;
  final String body;
  final String action;
  final int maxLength;
  final List<String> phrases;
  final bool blockInstead;
  final bool danger;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _valid => _text.text.trim().length >= 2;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.body, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
            const SizedBox(height: LammaSpace.md),
            if (widget.phrases.isNotEmpty)
              Wrap(
                spacing: LammaSpace.xs,
                runSpacing: LammaSpace.xs,
                children: [
                  for (final p in widget.phrases)
                    ActionChip(label: Text(p), onPressed: () => _text.text = p),
                ],
              ),
            const SizedBox(height: LammaSpace.sm),
            TextField(
              key: const ValueKey('mod-reason'),
              controller: _text,
              minLines: 2,
              maxLines: 4,
              maxLength: widget.maxLength,
              decoration: InputDecoration(hintText: l10n.modReasonHint),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.blockInstead)
          TextButton(
            onPressed: () => Navigator.pop(context, (reason: '', blockInstead: true)),
            child: Text(l10n.modBlockInstead, style: TextStyle(color: c.wrong)),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        TextButton(
          key: const ValueKey('mod-reason-send'),
          onPressed: _valid
              ? () => Navigator.pop(context, (reason: _text.text.trim(), blockInstead: false))
              : null,
          child: Text(
            widget.action,
            style: widget.danger && _valid ? TextStyle(color: c.wrong) : null,
          ),
        ),
      ],
    );
  }
}
