import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _page = PageController();
  int _index = 0;
  bool _ageConfirmed = false;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final prefs = ref.read(prefsProvider);
    await prefs.setAgeConfirmed(true);
    await prefs.setOnboardingDone(true);
    if (mounted) context.go(Routes.auth);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final slides = [
      (l10n.onboardTitle1, l10n.onboardBody1, MascotMood.happy, '⌨️ 🔘 👆 🗺️ 🔡'),
      (l10n.onboardTitle2, l10n.onboardBody2, MascotMood.celebrate, '🎙️ 🎥 💬'),
      (l10n.onboardTitle3, l10n.onboardBody3, MascotMood.thinking, '🔥 🏆 🎖️'),
    ];
    final isLast = _index == slides.length;
    return LammaScaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: isLast
                  ? const SizedBox(height: 48)
                  : TextButton(
                      onPressed: () => _page.animateToPage(
                        slides.length,
                        duration: Motion.enter,
                        curve: Motion.emphasized,
                      ),
                      child: Text(
                        l10n.skip,
                        style: LammaType.labelLg.copyWith(color: c.textSecondary),
                      ),
                    ),
            ),
            Expanded(
              child: PageView(
                controller: _page,
                onPageChanged: (i) => setState(() => _index = i),
                children: [
                  for (final (i, s) in slides.indexed)
                    _Slide(
                      index: i,
                      title: s.$1,
                      body: s.$2,
                      mood: s.$3,
                      emojis: s.$4,
                      active: _index == i,
                    ),
                  _AgeGate(
                    confirmed: _ageConfirmed,
                    onChanged: (v) => setState(() => _ageConfirmed = v),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i <= slides.length; i++)
                        AnimatedContainer(
                          duration: Motion.base,
                          curve: Motion.emphasized,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == _index ? 22 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: i == _index ? c.saffron : c.outlineStrong,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  LammaButton(
                    label: isLast ? l10n.getStarted : l10n.next,
                    onPressed: isLast
                        ? (_ageConfirmed ? _finish : null)
                        : () => _page.nextPage(duration: Motion.enter, curve: Motion.emphasized),
                    trailing: const Icon(Icons.arrow_forward_rounded),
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

class _Slide extends StatelessWidget {
  const _Slide({
    required this.index,
    required this.title,
    required this.body,
    required this.mood,
    required this.emojis,
    required this.active,
  });

  final int index;
  final String title;
  final String body;
  final MascotMood mood;
  final String emojis;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Hero(
            tag: 'mascot',
            child: Mascot(size: 150, mood: active ? mood : MascotMood.idle),
          ),
          const SizedBox(height: 12),
          Text(emojis, style: const TextStyle(fontSize: 28)),
          const SizedBox(height: 24),
          Text(
            title,
            style: LammaType.displayLg.copyWith(color: c.textPrimary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            body,
            style: LammaType.bodyLg.copyWith(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _AgeGate extends StatelessWidget {
  const _AgeGate({required this.confirmed, required this.onChanged});

  final bool confirmed;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Hero(
            tag: 'mascot',
            child: Mascot(size: 130, mood: MascotMood.thinking),
          ),
          const SizedBox(height: 24),
          Text(
            l10n.ageGateTitle,
            style: LammaType.displayLg.copyWith(color: c.textPrimary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            l10n.ageGateBody,
            style: LammaType.bodyLg.copyWith(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          GlowCard(
            glow: confirmed ? GlowLevel.soft : GlowLevel.none,
            accent: c.correct,
            onTap: () => onChanged(!confirmed),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: Motion.fast,
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: confirmed ? c.correct : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: confirmed ? c.correct : c.outlineStrong, width: 2),
                  ),
                  child: confirmed ? Icon(Icons.check_rounded, size: 20, color: c.onCorrect) : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.ageGateConfirm,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
