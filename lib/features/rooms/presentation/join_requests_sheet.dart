import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/room_controller.dart';
import '../domain/room_models.dart';

/// The host's button for players asking to come in, with how many are waiting.
class JoinRequestsButton extends ConsumerWidget {
  const JoinRequestsButton({required this.roomId, super.key});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(
      roomControllerProvider(roomId).select((s) => s.state?.joinRequests.length ?? 0),
    );
    return IconButton(
      key: const ValueKey('join-requests'),
      tooltip: context.l10n.joinRequests,
      onPressed: () => showJoinRequestsSheet(context, roomId),
      icon: Badge.count(
        count: count,
        isLabelVisible: count > 0,
        child: const Icon(LammaIcons.userAdd),
      ),
    );
  }
}

/// Players waiting for the host's answer, oldest first, each with Let in and Turn away.
Future<void> showJoinRequestsSheet(BuildContext context, String roomId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _JoinRequestsSheet(roomId: roomId),
  );
}

class _JoinRequestsSheet extends ConsumerStatefulWidget {
  const _JoinRequestsSheet({required this.roomId});

  final String roomId;

  @override
  ConsumerState<_JoinRequestsSheet> createState() => _JoinRequestsSheetState();
}

class _JoinRequestsSheetState extends ConsumerState<_JoinRequestsSheet> {
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(ref.read(roomControllerProvider(widget.roomId).notifier).refreshJoinRequests());
  }

  Future<void> _decide(JoinRequest r, {required bool approve}) async {
    setState(() => _busy.add(r.id));
    try {
      await ref
          .read(roomControllerProvider(widget.roomId).notifier)
          .decideJoinRequest(r.id, approve: approve);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy.remove(r.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final requests = ref.watch(
      roomControllerProvider(widget.roomId).select((s) => s.state?.joinRequests ?? const []),
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.joinRequests, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
            const SizedBox(height: LammaSpace.xs),
            Text(l10n.joinRequestsHint, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
            const SizedBox(height: LammaSpace.md),
            if (requests.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: LammaSpace.xl),
                child: Text(
                  l10n.joinRequestsNone,
                  style: LammaType.bodyMd.copyWith(color: c.textMuted),
                  textAlign: TextAlign.center,
                ),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.5),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final r in requests)
                      Padding(
                        padding: const EdgeInsets.only(bottom: LammaSpace.sm),
                        child: GlowCard(
                          padding: const EdgeInsets.all(LammaSpace.md),
                          child: Row(
                            children: [
                              UserAvatar(name: r.user.name, imageUrl: r.user.avatarUrl, size: 40),
                              const SizedBox(width: LammaSpace.md),
                              Expanded(
                                child: Text(
                                  r.user.name,
                                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              IconButton(
                                tooltip: l10n.joinRequestReject,
                                onPressed: _busy.contains(r.id)
                                    ? null
                                    : () => _decide(r, approve: false),
                                icon: Icon(LammaIcons.close, color: c.wrong),
                              ),
                              IconButton(
                                tooltip: l10n.joinRequestApprove,
                                onPressed: _busy.contains(r.id)
                                    ? null
                                    : () => _decide(r, approve: true),
                                icon: Icon(LammaIcons.check, color: c.correct),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
