import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../call/presentation/call_widgets.dart';
import '../../social/data/social_repository.dart';
import '../data/room_controller.dart';
import '../data/room_reactions.dart';
import '../domain/room_models.dart';
import '../domain/room_reaction.dart';

extension ReactionLook on ReactionKind {
  String label(L10n l10n) => switch (this) {
    ReactionKind.tomato => l10n.reactTomato,
    ReactionKind.heart => l10n.reactHeart,
    ReactionKind.laugh => l10n.reactLaugh,
    ReactionKind.zaghrouta => l10n.reactZaghrouta,
  };

  Sfx get sound => switch (this) {
    ReactionKind.tomato => Sfx.splat,
    ReactionKind.heart => Sfx.heart,
    ReactionKind.laugh => Sfx.laugh,
    ReactionKind.zaghrouta => Sfx.zaghrouta,
  };
}

/// The row every screen of a room keeps: the call's buttons, and the one that throws things.
class RoomBar extends ConsumerWidget {
  const RoomBar({required this.roomId, super.key});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(roomReactionsOnProvider(roomId))) return CallBar(roomId: roomId);
    return Row(
      children: [
        Expanded(child: CallBar(roomId: roomId)),
        const SizedBox(width: LammaSpace.sm),
        ReactButton(roomId: roomId),
      ],
    );
  }
}

/// Opens a small tray over itself: whom to throw at, and what. The tray is not a route, so a
/// match that moves on, or ends, is never stuck under it.
class ReactButton extends ConsumerStatefulWidget {
  const ReactButton({required this.roomId, super.key});

  final String roomId;

  static const openKey = Key('react-open');
  static Key throwKey(ReactionKind kind) => Key('react-${kind.name}');
  static Key targetKey(String? userId) => Key('react-at-${userId ?? 'all'}');

  @override
  ConsumerState<ReactButton> createState() => _ReactButtonState();
}

class _ReactButtonState extends ConsumerState<ReactButton> {
  final _menu = MenuController();

  /// Who it goes to, kept from one throw to the next; null is the whole room.
  String? _to;

  void _throw(ReactionKind kind) {
    ref.read(hapticsProvider).light();
    unawaited(ref.read(roomControllerProvider(widget.roomId).notifier).react(kind, toUserId: _to));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return MenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(0, LammaSpace.xs),
      reservedPadding: const EdgeInsets.all(LammaSpace.sm),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(c.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LammaRadius.lg + context.feel.radiusBoost),
            side: BorderSide(color: c.outline),
          ),
        ),
      ),
      menuChildren: [
        StatefulBuilder(
          builder: (context, setTray) => _Tray(
            roomId: widget.roomId,
            to: _to,
            onTo: (id) => setTray(() => _to = id),
            onThrow: _throw,
          ),
        ),
      ],
      builder: (context, menu, _) => Tooltip(
        message: l10n.reactOpen,
        child: Squishy(
          key: ReactButton.openKey,
          semanticLabel: l10n.reactOpen,
          onTap: () => menu.isOpen ? menu.close() : menu.open(),
          child: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: ShapeDecoration(color: c.surfaceRaised, shape: const CircleBorder()),
            child: LammaEmoji(ReactionKind.tomato.emoji, size: 26),
          ),
        ),
      ),
    );
  }
}

class _Tray extends ConsumerWidget {
  const _Tray({required this.roomId, required this.to, required this.onTo, required this.onThrow});

  final String roomId;
  final String? to;
  final ValueChanged<String?> onTo;
  final ValueChanged<ReactionKind> onThrow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final me = ref.watch(authControllerProvider.select((s) => s.user?.id));
    final blocked = ref.watch(blockedIdsProvider);
    final room = ref.watch(roomControllerProvider(roomId).select((s) => s.state));
    final others = [
      for (final p in <RoomPlayer>[...?room?.players, ...?room?.spectators])
        if (p.userId != me && p.connected && !blocked.contains(p.userId)) p,
    ];
    // Who was picked may have left since.
    final at = others.any((p) => p.userId == to) ? to : null;
    return SizedBox(
      width: math.min(MediaQuery.sizeOf(context).width - LammaSpace.gutter * 2, 320),
      child: Padding(
        padding: const EdgeInsets.all(LammaSpace.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.reactAtWhom, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
            const SizedBox(height: LammaSpace.sm),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Target(
                    key: ReactButton.targetKey(null),
                    label: l10n.reactEveryone,
                    picked: at == null,
                    onTap: () => onTo(null),
                    face: const SizedBox(
                      width: 40,
                      height: 40,
                      child: Center(child: LammaEmoji('👥', size: 28)),
                    ),
                  ),
                  for (final p in others)
                    _Target(
                      key: ReactButton.targetKey(p.userId),
                      label: p.name,
                      picked: at == p.userId,
                      onTap: () => onTo(p.userId),
                      face: UserAvatar(userId: p.userId, name: p.name, imageUrl: p.avatarUrl),
                    ),
                ],
              ),
            ),
            const SizedBox(height: LammaSpace.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final kind in ReactionKind.values)
                  Squishy(
                    key: ReactButton.throwKey(kind),
                    semanticLabel: kind.label(l10n),
                    onTap: () => onThrow(kind),
                    child: Container(
                      width: 60,
                      height: 60,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.surfaceRaised,
                        borderRadius: BorderRadius.circular(LammaRadius.md),
                      ),
                      child: LammaEmoji(kind.emoji, size: 38),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Target extends StatelessWidget {
  const _Target({
    required this.label,
    required this.picked,
    required this.onTap,
    required this.face,
    super.key,
  });

  final String label;
  final bool picked;
  final VoidCallback onTap;
  final Widget face;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      selected: picked,
      child: Squishy(
        semanticLabel: label,
        onTap: onTap,
        child: SizedBox(
          width: 64,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: picked ? c.saffron : Colors.transparent, width: 2.5),
                ),
                child: face,
              ),
              const SizedBox(height: 2),
              ExcludeSemantics(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: LammaType.labelMd.copyWith(
                    color: picked ? c.textPrimary : c.textSecondary,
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

/// Everything thrown in the room, over [child]: it flies up the edge of the screen and lands
/// in the header, with who threw it at whom. It never takes a touch and never rests on the
/// question; at most [maxShown] are up at once, and the ones after them are let go.
class ReactionLayer extends ConsumerStatefulWidget {
  const ReactionLayer({required this.roomId, required this.child, super.key});

  final String roomId;
  final Widget child;

  static const maxShown = 3;

  /// How long one is on the screen, from the throw to the last of its label.
  static const shownFor = Duration(milliseconds: 2200);

  @override
  ConsumerState<ReactionLayer> createState() => _ReactionLayerState();
}

class _ReactionLayerState extends ConsumerState<ReactionLayer> {
  /// A burst of throws is one sound every so often, not one each.
  static const _soundGap = Duration(milliseconds: 350);

  final _shown = <int, ({RoomReaction reaction, String from, String? to, int lane})>{};
  final _ends = <Timer>[];
  int _next = 0;
  DateTime? _lastSound;

  @override
  void dispose() {
    for (final t in _ends) {
      t.cancel();
    }
    super.dispose();
  }

  void _land(RoomReaction r) {
    // The lobby stays mounted under a match: only the screen on top shows it, once.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    // Held back while this screen was covered: its moment has passed.
    if (DateTime.now().difference(r.at) > const Duration(seconds: 2)) return;
    if (!ref.read(roomReactionsOnProvider(widget.roomId))) return;
    if (ref.read(blockedIdsProvider).contains(r.userId)) return;
    final now = DateTime.now();
    final me = ref.read(authControllerProvider).user?.id;
    if (_lastSound == null || now.difference(_lastSound!) > _soundGap) {
      _lastSound = now;
      unawaited(ref.read(sfxServiceProvider).play(r.kind.sound, volume: 0.6));
    }
    if (r.toUserId == me && r.userId != me) ref.read(hapticsProvider).light();
    if (_shown.length >= ReactionLayer.maxShown) return;
    final room = ref.read(roomControllerProvider(widget.roomId)).state;
    final taken = {for (final s in _shown.values) s.lane};
    final lane = [for (var i = 0; i < ReactionLayer.maxShown; i++) i]
        .firstWhere((i) => !taken.contains(i));
    final id = _next++;
    setState(
      () => _shown[id] = (
        reaction: r,
        from: room?.player(r.userId)?.name ?? '',
        to: switch (r.toUserId) {
          null => null,
          final to when to == me => context.l10n.reactAtYou,
          final to => room?.player(to)?.name ?? '',
        },
        lane: lane,
      ),
    );
    _ends
      ..removeWhere((t) => !t.isActive)
      ..add(
        Timer(ReactionLayer.shownFor, () {
          if (mounted) setState(() => _shown.remove(id));
        }),
      );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(roomReactionsProvider(widget.roomId), (_, next) {
      if (next.value case final r? when !next.isLoading) _land(r);
    });
    return Stack(
      children: [
        widget.child,
        if (_shown.isNotEmpty)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: Stack(
                  children: [
                    for (final MapEntry(key: id, value: s) in _shown.entries)
                      _Thrown(
                        key: ValueKey(id),
                        kind: s.reaction.kind,
                        from: s.from,
                        to: s.to,
                        lane: s.lane,
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Thrown extends StatefulWidget {
  const _Thrown({
    required this.kind,
    required this.from,
    required this.to,
    required this.lane,
    super.key,
  });

  final ReactionKind kind;
  final String from;
  final String? to;
  final int lane;

  @override
  State<_Thrown> createState() => _ThrownState();
}

class _ThrownState extends State<_Thrown> with SingleTickerProviderStateMixin {
  late final _ctrl = AnimationController(vsync: this, duration: ReactionLayer.shownFor)..forward();

  Widget _name(LammaColors c, String name) => Text(
    name,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: LammaType.labelMd.copyWith(color: c.textPrimary),
  );

  static const _pill = 40.0;
  static const _art = 44.0;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final flies = context.motion.decor;
    final size = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top + LammaSpace.xs;
    final pill = Container(
      height: _pill,
      padding: const EdgeInsetsDirectional.only(start: _art + 2, end: LammaSpace.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(LammaRadius.pill),
        border: Border.all(color: c.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: _name(c, widget.from)),
          if (widget.to case final to? when to.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xs),
              child: Icon(LammaIcons.arrowForward, size: LammaIconSize.sm, color: c.textMuted),
            ),
            Flexible(child: _name(c, to)),
          ],
        ],
      ),
    );
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final t = _ctrl.value;
        // A fifth of the time in the air, then it sits, then it goes.
        final fly = flies ? Curves.easeOutCubic.transform((t / 0.2).clamp(0.0, 1.0)) : 1.0;
        final land = flies ? ((t - 0.2) / 0.12).clamp(0.0, 1.0) : 1.0;
        final gone = ((t - 0.88) / 0.12).clamp(0.0, 1.0);
        final squash = flies ? math.sin(land * math.pi) * 0.28 : 0.0;
        final drop = (size.height - top - 140) * (1 - fly);
        return PositionedDirectional(
          top: top + widget.lane * (_pill + LammaSpace.xs),
          end: LammaSpace.sm,
          child: Opacity(
            opacity: 1 - gone,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: AlignmentDirectional.centerStart,
              children: [
                Opacity(opacity: land, child: child),
                Transform.translate(
                  offset: Offset(math.sin(fly * math.pi) * -18, drop),
                  child: Transform.rotate(
                    angle: (1 - fly) * 5,
                    child: Transform.scale(
                      scaleX: 1 + squash,
                      scaleY: 1 - squash,
                      child: LammaEmoji(widget.kind.emoji, size: _art),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: size.width * 0.6),
        child: pill,
      ),
    );
  }
}
