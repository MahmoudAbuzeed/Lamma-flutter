import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/domain/auth_validators.dart';
import 'widgets/intro_art_strip.dart';
import 'widgets/language_pill.dart';
import 'widgets/page_parallax.dart';

/// The intro before anything else: three slides, the style choice, then the age gate. Nour
/// hosts it from above the pages, with a line for each one and a joke when tapped.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const _slideCount = 3;
  static const _lookPage = _slideCount;
  static const _lastPage = _slideCount + 1;

  final _page = PageController();
  final _buddy = NourBuddyController();
  final _ageShake = ShakeController();
  final _ageBox = GlobalKey();
  final _name = TextEditingController();
  final _nameShake = ShakeController();
  final _nameBox = GlobalKey();
  int _index = 0;
  bool _ageConfirmed = false;
  bool _nameOk = false;
  bool _busy = false;

  /// The language Nour last spoke in: a switch on the first pages says her line again.
  Locale? _greetedIn;

  /// While Skip runs the pages past, Nour keeps quiet until it lands.
  bool _skipping = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context);
    if (locale == _greetedIn) return;
    final first = _greetedIn == null;
    _greetedIn = locale;
    if (first || !_skipping) _sayFor(_index, hop: !first);
  }

  @override
  void initState() {
    super.initState();
    _name.addListener(() {
      final ok = checkName(_name.text) == null;
      if (ok != _nameOk) setState(() => _nameOk = ok);
    });
  }

  @override
  void dispose() {
    _page.dispose();
    _buddy.dispose();
    _ageShake.dispose();
    _name.dispose();
    _nameShake.dispose();
    super.dispose();
  }

  void _play(Sfx sfx, {double volume = 0.7}) =>
      unawaited(ref.read(sfxServiceProvider).play(sfx, volume: volume));

  void _sayFor(int page, {bool hop = true}) {
    final l10n = context.l10n;
    final (line, mood) = switch (page) {
      0 => (l10n.introNourFormats, MascotMood.happy),
      1 => (l10n.introNourFriends, MascotMood.celebrate),
      2 => (l10n.introNourRewards, MascotMood.wow),
      _lookPage => (l10n.introNourLook, MascotMood.wow),
      _ when _ageConfirmed => (l10n.introNourAgeOk, MascotMood.cheer),
      _ => (l10n.introNourAge, MascotMood.thinking),
    };
    _buddy.say(line, mood: mood, hop: hop);
  }

  void _onPageChanged(int i) {
    setState(() => _index = i);
    if (!_skipping) _sayFor(i);
  }

  Future<void> _skip() async {
    final target = _index < _lookPage ? _lookPage : _lastPage;
    _skipping = true;
    await _page.animateToPage(target, duration: Motion.enter, curve: Motion.emphasized);
    _skipping = false;
    if (!mounted) return;
    if (_index == _lookPage && target == _lookPage) {
      _buddy.say(context.l10n.introNourSkipped, mood: MascotMood.oops, hop: true);
    } else {
      _sayFor(_index);
    }
  }

  void _tapBuddy() {
    ref.read(hapticsProvider).light();
    _play(Sfx.tap, volume: 0.5);
  }

  Future<void> _pickLanguage(AppLocale locale) async {
    ref.read(hapticsProvider).tap();
    try {
      await ref.read(authControllerProvider.notifier).setLocale(locale);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _tapTile() {
    ref.read(hapticsProvider).tap();
    _play(Sfx.tap, volume: 0.4);
  }

  void _pickLook(LammaLook look) {
    unawaited(ref.read(themeLookControllerProvider.notifier).set(look, source: 'intro'));
    final l10n = context.l10n;
    final blossom = look == LammaLook.blossom;
    _buddy.say(
      blossom ? l10n.introNourBlossom : l10n.introNourClassic,
      mood: blossom ? MascotMood.celebrate : MascotMood.cheer,
      hop: true,
    );
  }

  void _setAge(bool confirmed) {
    setState(() => _ageConfirmed = confirmed);
    ref.read(hapticsProvider).tap();
    if (confirmed) {
      _play(Sfx.correctShort, volume: 0.6);
      _buddy.say(context.l10n.introNourAgeOk, mood: MascotMood.cheer, hop: true);
    } else {
      _buddy.say(context.l10n.introNourAge, mood: MascotMood.thinking);
    }
  }

  /// The last button tapped before a name is written or the age box is ticked: the one
  /// still missing comes into view (a short phone at a large text size scrolls the page),
  /// shakes, and Nour points at it.
  void _nudgeAge() {
    ref.read(hapticsProvider).wrong();
    if (!_nameOk) {
      final box = _nameBox.currentContext;
      if (box != null) {
        Scrollable.ensureVisible(box, duration: Motion.enter, alignment: 0.5);
      }
      _nameShake.shake();
      final l10n = context.l10n;
      _buddy.say(
        _name.text.trim().isEmpty ? l10n.guestNameTitle : l10n.errNameShort,
        mood: MascotMood.thinking,
        hop: true,
      );
      return;
    }
    final box = _ageBox.currentContext;
    if (box != null) {
      Scrollable.ensureVisible(box, duration: Motion.enter, alignment: 0.5);
    }
    _ageShake.shake();
    _buddy.say(context.l10n.introNourAgeHint, mood: MascotMood.oops, hop: true);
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
    if (!mounted) return;
    ref.read(hapticsProvider).correct();
    _play(Sfx.correct);
    _buddy.say(context.l10n.nourLetsGo, mood: MascotMood.celebrate, hop: true);
    try {
      await ref.read(authControllerProvider.notifier).continueAsGuest(name: _name.text.trim());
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
      (l10n.onboardTitle1, l10n.onboardBody1, const ['⌨️', '🔘', '👆', '🗺️', '🔡']),
      // Calls are promised only while the server can place them.
      ref.watch(flagProvider(FlagKeys.voiceCalls))
          ? (l10n.onboardTitle2, l10n.onboardBody2, const ['🎙️', '🎥', '💬'])
          : (l10n.onboardTitle2, l10n.onboardBody2NoCalls, const ['🔗', '🎉', '💬']),
      (l10n.onboardTitle3, l10n.onboardBody3, const ['🐈', '🏆', '🎖️']),
    ];
    final isLast = _index == _lastPage;
    return LammaScaffold(
      ambient: true,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: LammaSpace.lg, end: LammaSpace.xs),
              child: Row(
                children: [
                  Flexible(
                    child: LanguagePill(
                      locale: ref.watch(localeControllerProvider),
                      onChanged: _pickLanguage,
                    ),
                  ),
                  const Spacer(),
                  if (!isLast)
                    TextButton(
                      onPressed: _skip,
                      child: Text(
                        l10n.skip,
                        style: LammaType.labelLg.copyWith(color: c.textSecondary),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl),
              child: NourBuddy(
                controller: _buddy,
                // A short phone keeps her smaller, so the style cards still fit under her.
                size: MediaQuery.sizeOf(context).height < 700 ? 80 : 96,
                jokes: [l10n.nourJoke1, l10n.nourJoke2, l10n.nourJoke3, l10n.nourJoke4],
                onTap: _tapBuddy,
                heroTag: 'mascot',
              ),
            ),
            Expanded(
              child: PageView(
                controller: _page,
                onPageChanged: _onPageChanged,
                children: [
                  for (final (i, (title, body, emojis)) in slides.indexed)
                    _Slide(
                      controller: _page,
                      index: i,
                      title: title,
                      body: body,
                      emojis: emojis,
                      onTileTap: _tapTile,
                    ),
                  _LookPage(look: ref.watch(themeLookControllerProvider), onPick: _pickLook),
                  _AgeGate(
                    confirmed: _ageConfirmed,
                    shake: _ageShake,
                    boxKey: _ageBox,
                    onChanged: _setAge,
                    name: _name,
                    nameShake: _nameShake,
                    nameBox: _nameBox,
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
                      for (var i = 0; i <= _lastPage; i++)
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
                  // A disabled button takes no taps, so this one hears the tap that comes
                  // before the age box is ticked.
                  GestureDetector(
                    onTap: isLast && !(_ageConfirmed && _nameOk) ? _nudgeAge : null,
                    child: LammaButton(
                      label: isLast ? l10n.getStarted : l10n.next,
                      loading: _busy,
                      onPressed: isLast
                          ? (_ageConfirmed && _nameOk && !_busy ? _finish : null)
                          : () => _page.nextPage(duration: Motion.enter, curve: Motion.emphasized),
                      trailing: const Icon(LammaIcons.arrowForward),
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

class _Slide extends StatelessWidget {
  const _Slide({
    required this.controller,
    required this.index,
    required this.title,
    required this.body,
    required this.emojis,
    required this.onTileTap,
  });

  final PageController controller;
  final int index;
  final String title;
  final String body;
  final List<String> emojis;
  final VoidCallback onTileTap;

  static const _textStep = Duration(milliseconds: 120);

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
            PageParallax(
              controller: controller,
              index: index,
              depth: 0.3,
              child: IntroArtStrip(emojis: emojis, onTileTap: onTileTap),
            ),
            const SizedBox(height: LammaSpace.xl),
            StaggerIn(
              index: 1,
              step: _textStep,
              child: Text(
                title,
                style: LammaType.displayLg.copyWith(color: c.textPrimary),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: LammaSpace.md),
            StaggerIn(
              index: 2,
              step: _textStep,
              child: Text(
                body,
                style: LammaType.bodyLg.copyWith(color: c.textSecondary),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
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

/// The last page: the name the others will see, and the age box.
class _AgeGate extends StatelessWidget {
  const _AgeGate({
    required this.confirmed,
    required this.shake,
    required this.boxKey,
    required this.onChanged,
    required this.name,
    required this.nameShake,
    required this.nameBox,
  });

  final bool confirmed;
  final ShakeController shake;
  final GlobalKey boxKey;
  final ValueChanged<bool> onChanged;
  final TextEditingController name;
  final ShakeController nameShake;
  final GlobalKey nameBox;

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
              l10n.guestNameTitle,
              style: LammaType.displayLg.copyWith(color: c.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.xs),
            Text(
              l10n.guestNameBody,
              style: LammaType.bodyLg.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.md),
            Shake(
              key: nameBox,
              controller: nameShake,
              child: GuestNameField(controller: name),
            ),
            const SizedBox(height: LammaSpace.xl),
            Text(
              l10n.ageGateTitle,
              style: LammaType.displaySm.copyWith(color: c.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.md),
            Text(
              l10n.ageGateBody,
              style: LammaType.bodyLg.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.xl),
            Shake(
              key: boxKey,
              controller: shake,
              child: GlowCard(
                borderSide: confirmed ? BorderSide(color: c.correct, width: 2) : null,
                onTap: () => onChanged(!confirmed),
                padding: const EdgeInsets.symmetric(
                  horizontal: LammaSpace.lg,
                  vertical: LammaSpace.md,
                ),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: Motion.fast,
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: confirmed ? c.correct : c.correct.withValues(alpha: 0),
                        borderRadius: BorderRadius.circular(LammaRadius.xs),
                        border: Border.all(
                          color: confirmed ? c.correct : c.outlineStrong,
                          width: 2,
                        ),
                      ),
                      child: confirmed
                          ? PopIn(
                              child: Icon(
                                LammaIcons.check,
                                size: LammaIconSize.sm,
                                color: c.onCorrect,
                              ),
                            )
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
            ),
          ],
        ),
      ),
    );
  }
}
