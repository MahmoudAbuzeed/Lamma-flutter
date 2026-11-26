import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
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
  bool _busy = false;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  /// Straight into the app: a guest session is made here, so nobody meets a
  /// sign-in screen before their first quiz. The router leaves this screen as
  /// soon as the session exists. When the server will not make one (guests
  /// switched off, no network) the welcome screen takes over.
  Future<void> _finish() async {
    if (_busy) return;
    setState(() => _busy = true);
    final prefs = ref.read(prefsProvider);
    await prefs.setAgeConfirmed(true);
    await prefs.setOnboardingDone(true);
    if (!ref.read(flagProvider(FlagKeys.guestPlay))) {
      if (mounted) context.go(Routes.auth);
      return;
    }
    try {
      await ref.read(authControllerProvider.notifier).continueAsGuest();
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
      context.go(Routes.auth);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final slides = [
      (
        l10n.onboardTitle1,
        l10n.onboardBody1,
        MascotMood.happy,
        const ['⌨️', '🔘', '👆', '🗺️', '🔡'],
      ),
      (l10n.onboardTitle2, l10n.onboardBody2, MascotMood.celebrate, const ['🎙️', '🎥', '💬']),
      (l10n.onboardTitle3, l10n.onboardBody3, MascotMood.thinking, const ['🐈', '🏆', '🎖️']),
    ];
    // The slides, then the style choice, then the age gate.
    final lookPage = slides.length;
    final lastPage = slides.length + 1;
    final isLast = _index == lastPage;
    return LammaScaffold(
      ambient: true,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: isLast
                  ? const SizedBox(height: 48)
                  : TextButton(
                      onPressed: () => _page.animateToPage(
                        _index < lookPage ? lookPage : lastPage,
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
                  _LookPage(
                    look: ref.watch(themeLookControllerProvider),
                    onPick: (look) =>
                        ref.read(themeLookControllerProvider.notifier).set(look, source: 'intro'),
                  ),
                  _AgeGate(
                    confirmed: _ageConfirmed,
                    onChanged: (v) => setState(() => _ageConfirmed = v),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(LammaSpace.xl, 0, LammaSpace.xl, LammaSpace.xl),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i <= lastPage; i++)
                        AnimatedContainer(
                          duration: Motion.base,
                          curve: Motion.emphasized,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == _index ? LammaSpace.xl : LammaSpace.sm,
                          height: LammaSpace.sm,
                          decoration: ShapeDecoration(
                            color: i == _index ? c.saffron : c.outlineStrong,
                            shape: const StadiumBorder(),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: LammaSpace.xl),
                  LammaButton(
                    label: isLast ? l10n.getStarted : l10n.next,
                    loading: _busy,
                    onPressed: isLast
                        ? (_ageConfirmed && !_busy ? _finish : null)
                        : () => _page.nextPage(duration: Motion.enter, curve: Motion.emphasized),
                    trailing: const Icon(LammaIcons.arrowForward),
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
  final List<String> emojis;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Scrolls only when a short phone at a large text size cannot hold the slide.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Hero(
              tag: 'mascot',
              child: Mascot(size: 150, mood: active ? mood : MascotMood.idle),
            ),
            const SizedBox(height: LammaSpace.lg),
            _ArtStrip(emojis: emojis),
            const SizedBox(height: LammaSpace.xl),
            Text(
              title,
              style: LammaType.displayLg.copyWith(color: c.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.md),
            Text(
              body,
              style: LammaType.bodyLg.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// What a slide is about, as art on a row of paper tiles. The tiles share the width, so five
/// fit a narrow phone and three stay a comfortable size.
class _ArtStrip extends StatelessWidget {
  const _ArtStrip({required this.emojis});

  final List<String> emojis;

  static const double _gap = LammaSpace.sm;
  static const double _maxTile = 72;
  static const double _minArt = 40;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final n = emojis.length;
        final tile = ((box.maxWidth - (n - 1) * _gap) / n).clamp(_minArt + 2, _maxTile);
        final art = (tile * 0.62).clamp(_minArt, tile - 2);
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final (i, emoji) in emojis.indexed) ...[
              if (i > 0) const SizedBox(width: _gap),
              StaggerIn(
                index: i,
                child: SizedBox.square(
                  dimension: tile,
                  child: GlowCard(
                    padding: EdgeInsets.zero,
                    radius: LammaRadius.md,
                    child: Center(child: LammaEmoji(emoji, size: art)),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// The style choice: each look drawn in its own colours. Picking one restyles the whole
/// intro at once.
class _LookPage extends StatelessWidget {
  const _LookPage({required this.look, required this.onPick});

  final LammaLook look;
  final ValueChanged<LammaLook> onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.lookPickTitle,
              style: LammaType.displayLg.copyWith(color: c.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.md),
            Text(
              l10n.lookPickBody,
              style: LammaType.bodyLg.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.xl),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, option) in LammaLook.values.indexed) ...[
                    if (i > 0) const SizedBox(width: LammaSpace.md),
                    Expanded(
                      child: LookChoiceCard(
                        key: ValueKey(option),
                        look: option,
                        selected: option == look,
                        onTap: () => onPick(option),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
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
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Hero(
            tag: 'mascot',
            child: Mascot(size: 130, mood: MascotMood.thinking),
          ),
          const SizedBox(height: LammaSpace.xl),
          Text(
            l10n.ageGateTitle,
            style: LammaType.displayLg.copyWith(color: c.textPrimary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: LammaSpace.md),
          Text(
            l10n.ageGateBody,
            style: LammaType.bodyLg.copyWith(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: LammaSpace.xl),
          GlowCard(
            borderSide: confirmed ? BorderSide(color: c.correct, width: 2) : null,
            onTap: () => onChanged(!confirmed),
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.md),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: Motion.fast,
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: confirmed ? c.correct : c.correct.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(LammaRadius.xs),
                    border: Border.all(color: confirmed ? c.correct : c.outlineStrong, width: 2),
                  ),
                  child: confirmed
                      ? Icon(LammaIcons.check, size: LammaIconSize.sm, color: c.onCorrect)
                      : null,
                ),
                const SizedBox(width: LammaSpace.md),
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
