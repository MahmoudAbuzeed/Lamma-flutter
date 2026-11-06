import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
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
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();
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
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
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
    return PopScope(
      onPopInvokedWithResult: (_, _) => ref.read(showdownControllerProvider.notifier).cancel(),
      child: LammaScaffold(
        accent: c.coral,
        appBar: AppBar(backgroundColor: Colors.transparent, title: const Text('⚔️')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 220,
                height: 220,
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, child) =>
                      CustomPaint(painter: _RadarPainter(_pulse.value, c.coral), child: child),
                  child: const Center(child: Mascot(size: 90, mood: MascotMood.thinking)),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                switch (s.status) {
                  ShowdownStatus.matched => '${s.opponentName} ${s.isBot ? '🤖' : '🙂'}',
                  ShowdownStatus.error => s.errorCode ?? l10n.errorGeneric,
                  _ => l10n.showdownQueue,
                },
                style: LammaType.displaySm.copyWith(color: c.textPrimary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              if (s.status == ShowdownStatus.queued)
                LammaButton(
                  label: l10n.cancel,
                  kind: LammaButtonKind.ghost,
                  expand: false,
                  onPressed: () {
                    ref.read(showdownControllerProvider.notifier).cancel();
                    context.pop();
                  },
                ),
            ],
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
  bool shouldRepaint(_RadarPainter old) => old.t != t;
}
