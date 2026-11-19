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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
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
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final pane = LammaPanes.of(_hue);
    final s = ref.watch(showdownControllerProvider);
    ref.listen(showdownControllerProvider.select((s) => s.roomId), (_, roomId) async {
      if (roomId == null || _joinedRoom == roomId) return;
      _joinedRoom = roomId;
      await ref.read(roomControllerProvider(roomId).notifier).join();
    });
    if (s.roomId != null) {
      ref.listen(roomControllerProvider(s.roomId!).select((r) => r.matchId), (_, matchId) {
        if (matchId != null && mounted) {
          context.pushReplacement('${Routes.match(matchId)}?room=${s.roomId}&showdown=1');
        }
      });
    }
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
