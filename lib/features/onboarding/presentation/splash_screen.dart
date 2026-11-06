import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lottie/lottie.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/router/splash_gate.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';

/// The Lamma mark assembles itself (friends rise into the ring, the question
/// mark swings in, the small group lands as its dot), then the wordmark rises.
/// Session bootstrap runs underneath; the router leaves once both are done.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> with SingleTickerProviderStateMixin {
  /// Frame 90 of 150: the dot group has landed and the wordmark starts to rise.
  static const double _wordmarkAt = 90 / 150;

  late final AnimationController _mark = AnimationController(vsync: this);
  bool _wordmark = false;

  @override
  void initState() {
    super.initState();
    _mark
      ..addListener(() {
        if (!_wordmark && _mark.value >= _wordmarkAt) setState(() => _wordmark = true);
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _open();
      });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => ref.read(authControllerProvider.notifier).bootstrap(),
    );
  }

  void _open() {
    if (mounted) ref.read(splashGateProvider.notifier).open();
  }

  void _onLoaded(LottieComposition composition) {
    _mark.duration = composition.duration;
    if (context.motion.structure) {
      _mark.forward();
    } else {
      _mark.value = 1;
      setState(() => _wordmark = true);
      _open();
    }
  }

  @override
  void dispose() {
    _mark.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rise = context.motion.structure ? const Duration(milliseconds: 600) : Duration.zero;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: LammaBrand.teal,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Lottie.asset(
                'assets/lottie/lamma_splash.json',
                controller: _mark,
                onLoaded: _onLoaded,
                width: 220,
                height: 220,
                frameRate: FrameRate.max,
              ),
              Transform.translate(
                offset: const Offset(0, -4),
                child: AnimatedSlide(
                  offset: _wordmark ? Offset.zero : const Offset(0, 0.2),
                  duration: rise,
                  curve: const Cubic(0.22, 0.61, 0.36, 1),
                  child: AnimatedOpacity(
                    opacity: _wordmark ? 1 : 0,
                    duration: rise,
                    curve: const Cubic(0.22, 0.61, 0.36, 1),
                    child: Column(
                      children: [
                        Text(
                          'لمّة',
                          style: LammaType.wordmarkArabic.copyWith(color: LammaBrand.cream),
                          textDirection: TextDirection.rtl,
                        ),
                        Text(
                          'LAMMA',
                          style: LammaType.wordmarkLatin.copyWith(
                            color: LammaBrand.cream.withValues(alpha: 0.8),
                          ),
                          textDirection: TextDirection.ltr,
                        ),
                      ],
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
