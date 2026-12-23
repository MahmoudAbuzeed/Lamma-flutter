import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/auth/auth_repository.dart';
import '../../../core/auth/auth_state.dart';
import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/error_codes.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import 'auth_upgrade.dart';
import 'phone_code_screen.dart';
import 'widgets/auth_backdrop.dart';
import 'widgets/phone_code_words.dart';
import 'widgets/phone_sign_in_form.dart';

/// The welcome screen. New players never see it: the intro makes them a guest
/// and opens the app. It is what a signed-out player lands on (after logging
/// out, an expired session, or when no guest could be made), and what a guest
/// opens to sign in.
///
/// A phone number leads while the server can send codes; Google, Apple and email
/// sit under it as round buttons. Without phone sign-in, email leads.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  /// Below this much room (an iPhone SE), the welcome card gives up its second line.
  static const _shortHeight = 680.0;

  final _buddy = NourBuddyController();
  final _doodles = DoodleController();
  String? _busy;
  Timer? _greetings;
  int _greeting = 0;
  bool _greeted = false;

  /// Why the last phone try failed, under the form's button.
  String? _phoneError;

  /// The number box has the keyboard, which takes half the screen: Nour steps back.
  bool _typing = false;

  /// Set when the player taps Nour or starts on the number, so her greetings stop
  /// talking over her jokes and hints.
  bool _chatted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_greeted) return;
    _greeted = true;
    _buddy.say(_greetingsOf(context).first);
    // Nour cycles her greetings while the player looks around; a still screen keeps the first.
    if (context.motion.decor) {
      _greetings = Timer.periodic(const Duration(seconds: 6), (_) {
        if (!mounted || _chatted || _busy != null) return;
        final lines = _greetingsOf(context);
        _greeting = (_greeting + 1) % lines.length;
        _buddy.say(lines[_greeting], mood: _greeting.isEven ? MascotMood.happy : MascotMood.wow);
      });
    }
  }

  @override
  void dispose() {
    _greetings?.cancel();
    _buddy.dispose();
    _doodles.dispose();
    super.dispose();
  }

  List<String> _greetingsOf(BuildContext context) {
    final l10n = context.l10n;
    return [l10n.nourHello1, l10n.nourHello2, l10n.nourHello3];
  }

  /// [action] answers false when the player closed the provider's sheet: nothing to cheer.
  Future<void> _run(String key, Future<Object?> Function() action) async {
    setState(() => _busy = key);
    _buddy.say(context.l10n.nourChecking, mood: MascotMood.thinking);
    try {
      final done = await action();
      if (!mounted) return;
      if (done == false) {
        _buddy.say(context.l10n.nourOops);
      } else {
        _doodles.cheer();
        _buddy.say(context.l10n.nourLetsGo, mood: MascotMood.celebrate, hop: true);
      }
    } catch (e) {
      if (mounted) {
        _doodles.startle();
        _buddy.say(context.l10n.nourOops, mood: MascotMood.oops);
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _sendCode(String phone, PhoneCountry country) async {
    final l10n = context.l10n;
    setState(() {
      _busy = 'phone';
      _phoneError = null;
    });
    _buddy.say(l10n.nourChecking, mood: MascotMood.thinking);
    try {
      final sent = await ref
          .read(authControllerProvider.notifier)
          .startPhone(phone: phone, country: country.code);
      if (!mounted) return;
      _buddy.say(PhoneCodeWords(l10n, sent.channel).nourSent, mood: MascotMood.cheer, hop: true);
      unawaited(
        context.push(
          phoneCodeLocation(
            context,
            phone: sent.phone,
            wait: sent.resendInSeconds,
            channel: sent.channel,
          ),
        ),
      );
    } on ApiHttpError catch (e) {
      if (!mounted) return;
      // A code went out under a minute ago and still works: type that one.
      if (e.code == ErrorCodes.phoneCodeCooldown && e.params?['phone'] is String) {
        unawaited(
          context.push(
            phoneCodeLocation(
              context,
              phone: e.params!['phone'] as String,
              wait: (e.params?['seconds'] as num?)?.toInt() ?? 60,
              channel: e.params?['channel'] as String?,
            ),
          ),
        );
        return;
      }
      _doodles.startle();
      _buddy.say(l10n.nourOops, mood: MascotMood.oops);
      if (e.isFlagOff) {
        // Phone sign-in closed meanwhile: the flags hide the form and email leads.
        unawaited(ref.read(featureFlagsControllerProvider.notifier).refresh());
      } else {
        setState(() => _phoneError = describeError(context, e));
      }
    } catch (e) {
      if (!mounted) return;
      _doodles.startle();
      _buddy.say(l10n.nourOops, mood: MascotMood.oops);
      setState(() => _phoneError = describeError(context, e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _phoneFocusChanged(bool focused) {
    setState(() => _typing = focused);
    if (!focused) return;
    _chatted = true;
    _buddy.say(context.l10n.nourPhone, mood: MascotMood.thinking);
  }

  /// A guest is asked for a name first, so friends playing together can tell who is who.
  Future<void> _continueAsGuest() async {
    final name = await askGuestName(context);
    if (name == null || !mounted) return;
    await _run(
      'guest',
      () => ref.read(authControllerProvider.notifier).continueAsGuest(name: name),
    );
  }

  void _tapBuddy() {
    _chatted = true;
    ref.read(hapticsProvider).light();
    unawaited(ref.read(sfxServiceProvider).play(Sfx.tap, volume: 0.5));
  }

  @override
  Widget build(BuildContext context) {
    // A guest who tapped "Sign in": a way back, no "continue without an
    // account" (they already are), and email leads to making an account.
    final upgrade = inAuthUpgrade(context);
    final guestOn = ref.watch(flagProvider(FlagKeys.guestPlay));
    final phoneOn = ref.watch(flagProvider(FlagKeys.phoneAuth));
    final reason = ref.watch(
      authControllerProvider.select((s) => s is SignedOut ? s.reason : null),
    );
    final ended =
        reason == SignOutReason.sessionExpired || reason == SignOutReason.signedOutEverywhere;
    return LammaScaffold(
      appBar: upgrade ? const LammaAppBar() : null,
      ambient: true,
      body: Stack(
        children: [
          Positioned.fill(child: TriviaDoodles(controller: _doodles)),
          SafeArea(
            // Fills the screen when there is room and scrolls when there is not: four
            // ways in at a large text size are taller than a short phone.
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _content(
                        context,
                        upgrade: upgrade,
                        guestOn: guestOn,
                        phoneOn: phoneOn,
                        ended: ended,
                        short: box.maxHeight < _shortHeight,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _content(
    BuildContext context, {
    required bool upgrade,
    required bool guestOn,
    required bool phoneOn,
    required bool ended,
    required bool short,
  }) {
    final l10n = context.l10n;
    final c = context.colors;
    final auth = ref.read(authControllerProvider.notifier);
    final social = ref.read(socialSignInProvider);
    final subtitle = switch ((upgrade, ended, guestOn)) {
      (true, _, _) => l10n.signInBody,
      (_, true, _) => l10n.authSessionEnded,
      (_, _, true) => l10n.authSubtitle,
      _ => l10n.signInBody,
    };
    final typing = _typing && phoneOn;
    // A short phone keeps the line under the title only when it says the session ended,
    // so every way in still fits without scrolling.
    final showSubtitle = !typing && (!short || ended);
    final idle = _busy == null;
    void email() => context.push(upgrade ? Routes.registerUpgrade : Routes.login);

    var order = 0;
    Widget bounce(Widget child) => _BounceIn(index: order++, child: child);

    return [
      const Spacer(),
      const SizedBox(height: LammaSpace.md),
      _PaneEntrance(
        child: _WelcomePane(
          buddy: _buddy,
          buddySize: typing ? 56 : (short ? 64 : 80),
          title: upgrade ? l10n.signInTitle : l10n.authTitle,
          subtitle: showSubtitle ? subtitle : null,
          jokes: [l10n.nourJoke1, l10n.nourJoke2, l10n.nourJoke3, l10n.nourJoke4],
          onBuddyTap: _tapBuddy,
        ),
      ),
      const Spacer(),
      const SizedBox(height: LammaSpace.lg),
      if (phoneOn)
        bounce(
          PhoneSignInForm(
            loading: _busy == 'phone',
            enabled: idle,
            error: _phoneError,
            onSubmit: _sendCode,
            onFocusChanged: _phoneFocusChanged,
          ),
        )
      else
        bounce(
          LammaButton(
            label: l10n.signInWithEmail,
            icon: const Icon(LammaIcons.mail),
            onPressed: idle ? email : null,
          ),
        ),
      if (upgrade) ...[
        const SizedBox(height: LammaSpace.sm),
        Text(
          phoneOn ? l10n.phoneUpgradeNote : l10n.signInEmailNote,
          style: LammaType.labelMd.copyWith(color: c.textMuted),
          textAlign: TextAlign.center,
        ),
      ],
      const SizedBox(height: LammaSpace.lg),
      bounce(
        SignInCircles(
          onGoogle: social.googleAvailable ? () => _run('google', auth.signInWithGoogle) : null,
          onApple: social.appleAvailable ? () => _run('apple', auth.signInWithApple) : null,
          onEmail: phoneOn ? email : null,
          busy: switch (_busy) {
            'google' => SignInMethod.google,
            'apple' => SignInMethod.apple,
            _ => null,
          },
          enabled: idle,
        ),
      ),
      if (!upgrade && guestOn) ...[
        const SizedBox(height: LammaSpace.md),
        bounce(
          LammaButton(
            label: l10n.continueAsGuest,
            kind: LammaButtonKind.ghost,
            loading: _busy == 'guest',
            onPressed: idle ? _continueAsGuest : null,
          ),
        ),
      ],
      const SizedBox(height: LammaSpace.lg),
    ];
  }
}

/// The screen's one glass pane: Nour and her bubble over the title.
class _WelcomePane extends StatelessWidget {
  const _WelcomePane({
    required this.buddy,
    required this.buddySize,
    required this.title,
    required this.jokes,
    required this.onBuddyTap,
    this.subtitle,
  });

  final NourBuddyController buddy;
  final double buddySize;
  final String title;

  /// Left out while the keyboard is up.
  final String? subtitle;
  final List<String> jokes;
  final VoidCallback onBuddyTap;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(PaneHue.teal);
    return GlassPane(
      hue: PaneHue.teal,
      hero: true,
      radius: LammaRadius.xl,
      glowAt: AlignmentDirectional.topStart,
      padding: const EdgeInsets.fromLTRB(
        LammaSpace.lg,
        LammaSpace.md,
        LammaSpace.lg,
        LammaSpace.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NourBuddy(
            controller: buddy,
            size: buddySize,
            jokes: jokes,
            onTap: onBuddyTap,
            heroTag: 'mascot',
          ),
          const SizedBox(height: LammaSpace.sm),
          _BouncyTitle(title, style: LammaType.displayLg.copyWith(color: pane.on)),
          if (subtitle case final subtitle?) ...[
            const SizedBox(height: LammaSpace.xs),
            Text(
              subtitle,
              style: LammaType.bodyMd.copyWith(color: pane.on.withValues(alpha: 0.88)),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// The title's words drop in one after another and land with a wobble. Whole words, never
/// letters, so Arabic keeps its joined shapes.
class _BouncyTitle extends StatelessWidget {
  const _BouncyTitle(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    if (!context.motion.decor) return Text(text, style: style, textAlign: TextAlign.center);
    final words = text.split(RegExp(r'\s+'));
    return Semantics(
      header: true,
      label: text,
      child: ExcludeSemantics(
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: (style.fontSize ?? 40) * 0.26,
          children: [
            for (final (i, word) in words.indexed)
              Text(word, style: style)
                  .animate(delay: 250.ms + 110.ms * i)
                  .fadeIn(duration: Motion.fast)
                  .moveY(begin: -36, end: 0, duration: Motion.slow, curve: Curves.bounceOut)
                  .then()
                  .shakeX(hz: 3, amount: 2, duration: Motion.base),
          ],
        ),
      ),
    );
  }
}

/// The pane springs up from small.
class _PaneEntrance extends StatelessWidget {
  const _PaneEntrance({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!context.motion.structure) return child;
    if (!context.motion.decor) return child.animate().fadeIn(duration: Motion.base);
    return child
        .animate()
        .fadeIn(duration: Motion.base)
        .scaleXY(begin: 0.82, end: 1, duration: Motion.celebrate, curve: Motion.springy);
  }
}

/// A sign-in button bouncing up into place, a beat after the one above it.
class _BounceIn extends StatelessWidget {
  const _BounceIn({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final motion = context.motion;
    if (!motion.structure) return child;
    if (!motion.decor) return child.animate().fadeIn(duration: Motion.base);
    return child
        .animate(delay: 420.ms + 90.ms * index)
        .fadeIn(duration: Motion.base)
        .moveY(begin: 40, end: 0, duration: Motion.slow, curve: Motion.overshoot)
        .scaleXY(begin: 0.92, end: 1, duration: Motion.slow, curve: Motion.overshoot);
  }
}
