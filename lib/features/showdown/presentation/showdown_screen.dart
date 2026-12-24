import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../rooms/data/room_controller.dart';
import '../data/showdown_controller.dart';

/// Queue for a 1v1: radar pulse while searching, then join the room the
/// server made and wait for `match:pending`.
class ShowdownScreen extends ConsumerStatefulWidget {
  const ShowdownScreen({super.key});

  @override
  ConsumerState<ShowdownScreen> createState() => _ShowdownScreenState();
}

class _ShowdownScreenState extends ConsumerState<ShowdownScreen>
    with SingleTickerProviderStateMixin {
  static const PaneHue _hue = PaneHue.ember;

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  );
  String? _joinedRoom;
  bool _opened = false;

  /// The room, held from the moment an opponent is found. A room controller nobody listens to
  /// is disposed in the middle of its join: the player then never hears the match, and is not
  /// brought back to the room after a dropped connection.
  ProviderSubscription<RoomSession>? _room;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(showdownControllerProvider.notifier)
          .queue(lang: ref.read(localeControllerProvider).wire);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The pulse is decoration: with motion reduced the rings hold still.
    if (context.motion.decor) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse
        ..stop()
        ..value = 0.5;
    }
  }

  @override
  void dispose() {
    _room?.close();
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _enterRoom(String roomId) async {
    if (_joinedRoom == roomId) return;
    _joinedRoom = roomId;
    _room?.close();
    _room = ref.listenManual(roomControllerProvider(roomId), (_, r) => _openMatch(r.matchId));
    final joined = await ref.read(roomControllerProvider(roomId).notifier).join();
    if (!mounted || joined || _opened) return;
    ref
        .read(showdownControllerProvider.notifier)
        .failed(ref.read(roomControllerProvider(roomId)).lastErrorCode);
  }

  /// Opens the match once, whoever names it first: the queue's answer, `match:pending`, or the
  /// room as the join found it.
  void _openMatch(String? matchId) {
    final roomId = _joinedRoom;
    if (matchId == null || roomId == null || _opened || !mounted) return;
    _opened = true;
    context.pushReplacement('${Routes.match(matchId)}?room=$roomId&showdown=1');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final pane = context.pane(_hue);
    final s = ref.watch(showdownControllerProvider);
    // Changes only: what an earlier 1v1 left in the state is cleared by `queue`, never entered.
    ref.listen(showdownControllerProvider.select((s) => (s.roomId, s.matchId)), (_, next) {
      final (roomId, matchId) = next;
      if (roomId == null) return;
      unawaited(_enterRoom(roomId));
      _openMatch(matchId);
    });
    final matched = s.status == ShowdownStatus.matched;
    final status = Text(
      switch (s.status) {
        ShowdownStatus.matched => s.opponentName,
        ShowdownStatus.error => s.errorCode ?? l10n.errorGeneric,
        _ => l10n.showdownQueue,
      },
      style: LammaType.displaySm.copyWith(color: pane.on),
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
    return PopScope(
      onPopInvokedWithResult: (_, _) => ref.read(showdownControllerProvider.notifier).cancel(),
      child: LammaScaffold(
        accent: c.coral,
        appBar: LammaAppBar(title: context.l10n.showdownTitle),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(LammaSpace.gutter),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GlassPane(
                  hue: _hue,
                  hero: true,
                  radius: LammaRadius.xl,
                  padding: const EdgeInsets.all(LammaSpace.xl),
                  glowAt: const Alignment(0, -0.3),
                  // The pane sizes its child loosely: without the full width the column hugs the
                  // start edge whenever no row inside it fills the pane.
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox.square(
                          dimension: 200,
                          child: RepaintBoundary(
                            child: AnimatedBuilder(
                              animation: _pulse,
                              builder: (context, child) => CustomPaint(
                                painter: _RadarPainter(_pulse.value, pane.on),
                                child: child,
                              ),
                              child: const Center(child: LammaEmoji('⚔', size: 84)),
                            ),
                          ),
                        ),
                        const SizedBox(height: LammaSpace.md),
                        if (matched)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(child: status),
                              const SizedBox(width: LammaSpace.sm),
                              LammaEmoji(s.isBot ? '🤖' : '🙂', size: LammaIconSize.xl),
                            ],
                          )
                        else
                          status,
                        const SizedBox(height: LammaSpace.xs),
                        Text(
                          l10n.showdownSubtitle,
                          style: LammaType.labelLg.copyWith(color: pane.onMuted),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: LammaSpace.lg),
                GlowCard(
                  padding: const EdgeInsets.all(LammaSpace.md),
                  child: Row(
                    children: [
                      const Mascot(size: 56, mood: MascotMood.thinking),
                      const SizedBox(width: LammaSpace.md),
                      Expanded(
                        child: Text(
                          l10n.modeHookShowdown,
                          style: LammaType.bodyMd.copyWith(color: c.textPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
                if (s.status == ShowdownStatus.queued) ...[
                  const SizedBox(height: LammaSpace.xl),
                  Center(
                    child: LammaButton(
                      label: l10n.cancel,
                      kind: LammaButtonKind.ghost,
                      expand: false,
                      onPressed: () {
                        ref.read(showdownControllerProvider.notifier).cancel();
                        context.pop();
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  _RadarPainter(this.t, this.color);

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1;
      canvas.drawCircle(
        center,
        size.width / 2 * p,
        Paint()
          ..color = color.withValues(alpha: (1 - p) * 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
  }

  @override
  bool shouldRepaint(_RadarPainter old) => old.t != t || old.color != color;
}
