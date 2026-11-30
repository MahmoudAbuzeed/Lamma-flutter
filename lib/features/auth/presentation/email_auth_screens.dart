import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/auth/auth_state.dart';
import '../../../core/errors/error_presenter.dart';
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
import '../domain/auth_validators.dart';
import 'auth_upgrade.dart';
import 'widgets/auth_method_switch.dart';
import 'widgets/auth_stage.dart';
import 'widgets/auth_tab_toggle.dart';
import 'widgets/password_meter.dart';
import 'widgets/resend_code_button.dart';

/// A field check, in the words the form shows under the box.
FormFieldValidator<String> _validator(
  BuildContext context,
  AuthFieldProblem? Function(String?) check,
) {
  final l10n = context.l10n;
  return (value) => switch (check(value)) {
    null => null,
    AuthFieldProblem.required => l10n.errRequired,
    AuthFieldProblem.emailInvalid => l10n.errEmailInvalid,
    AuthFieldProblem.nameShort => l10n.errNameShort,
    AuthFieldProblem.passwordShort => l10n.errPasswordShort,
    AuthFieldProblem.passwordLetter => l10n.errPasswordLetter,
    AuthFieldProblem.passwordDigit => l10n.errPasswordDigit,
    AuthFieldProblem.codeInvalid => l10n.errCodeInvalid,
  };
}

/// Quiet until the first submit, then each field answers as it is corrected.
AutovalidateMode _validateAfter(bool submitted) =>
    submitted ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled;

/// Spaces a form's rows and lets them arrive one after another.
List<Widget> _rows(List<Widget> children) => [
  for (final (i, w) in children.indexed)
    StaggerIn(
      index: i,
      child: Padding(
        padding: EdgeInsets.only(bottom: i == children.length - 1 ? 0 : LammaSpace.lg),
        child: w,
      ),
    ),
];

/// A password box with a way to check what was typed; the eye blinks when it changes.
class _PasswordField extends StatefulWidget {
  const _PasswordField({
    required this.label,
    required this.controller,
    required this.validator,
    required this.autofillHints,
    this.focusNode,
    this.onSubmitted,
    this.onHiddenChanged,
  });

  final String label;
  final TextEditingController controller;
  final FormFieldValidator<String> validator;
  final Iterable<String> autofillHints;
  final FocusNode? focusNode;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<bool>? onHiddenChanged;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final eye = Icon(
      _hidden ? LammaIcons.eye : LammaIcons.eyeOff,
      size: LammaIconSize.md,
      color: context.colors.textSecondary,
    );
    return LammaTextField(
      label: widget.label,
      controller: widget.controller,
      focusNode: widget.focusNode,
      obscure: _hidden,
      textInputAction: TextInputAction.done,
      autofillHints: widget.autofillHints,
      validator: widget.validator,
      textDirection: TextDirection.ltr,
      onSubmitted: widget.onSubmitted,
      suffix: IconButton(
        tooltip: _hidden ? l10n.showPassword : l10n.hidePassword,
        onPressed: () {
          setState(() => _hidden = !_hidden);
          widget.onHiddenChanged?.call(_hidden);
        },
        icon: context.motion.decor
            ? eye
                  .animate(key: ValueKey(_hidden))
                  .scaleY(begin: 0.1, end: 1, duration: Motion.enter, curve: Motion.overshoot)
            : eye,
      ),
    );
  }
}

enum AuthTab { login, register }

/// Logging in and making an account, one screen with a toggle between the two. The email
/// typed on one side goes along to the other. Phone sign-in shows, but is not ready yet.
class EmailAuthScreen extends ConsumerStatefulWidget {
  const EmailAuthScreen({super.key, this.initialTab = AuthTab.login, this.initialEmail});

  final AuthTab initialTab;

  /// Typed on the screen the player came from.
  final String? initialEmail;

  @override
  ConsumerState<EmailAuthScreen> createState() => _EmailAuthScreenState();
}

class _EmailAuthScreenState extends ConsumerState<EmailAuthScreen>
    with AuthStageReactions<EmailAuthScreen> {
  late var _tab = widget.initialTab;

  final _loginForm = GlobalKey<FormState>();
  late final _loginEmail = TextEditingController(text: widget.initialEmail ?? '');
  final _loginPassword = TextEditingController();
  final _loginEmailFocus = FocusNode();
  final _loginPasswordFocus = FocusNode();
  bool _loginHidden = true;
  bool _loginSubmitted = false;

  final _registerForm = GlobalKey<FormState>();
  final _name = TextEditingController();
  late final _registerEmail = TextEditingController(text: widget.initialEmail ?? '');
  final _registerPassword = TextEditingController();
  final _registerEmailFocus = FocusNode();
  final _registerPasswordFocus = FocusNode();
  bool _registerHidden = true;
  bool _registerSubmitted = false;

  /// The address the server said already has an account, until it is edited.
  String? _takenEmail;

  /// Why the last log-in failed, under its button: a toast would sit behind the keyboard.
  String? _loginError;
  Timer? _nameGreeting;
  bool _busy = false;
  bool _greeted = false;

  @override
  void initState() {
    super.initState();
    // A guest already told us their name; the account keeps it unless they change it.
    final user = ref.read(authControllerProvider).user;
    if (user != null && user.isGuest && !isDefaultGuestName(user.name)) _name.text = user.name;
    _registerEmail.addListener(_forgetTaken);
    _name.addListener(_onName);
    for (final focus in [_loginEmailFocus, _registerEmailFocus]) {
      focus.addListener(() {
        if (focus.hasFocus) say(context.l10n.nourEmail, mood: MascotMood.thinking);
      });
    }
    _loginPasswordFocus.addListener(() {
      if (_loginPasswordFocus.hasFocus) _sayPassword(_loginHidden);
    });
    _registerPasswordFocus.addListener(() {
      if (_registerPasswordFocus.hasFocus) _sayPassword(_registerHidden);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_greeted) return;
    _greeted = true;
    _greet(hop: false);
  }

  @override
  void dispose() {
    _nameGreeting?.cancel();
    for (final c in [_loginEmail, _loginPassword, _name, _registerEmail, _registerPassword]) {
      c.dispose();
    }
    for (final f in [
      _loginEmailFocus,
      _loginPasswordFocus,
      _registerEmailFocus,
      _registerPasswordFocus,
    ]) {
      f.dispose();
    }
    super.dispose();
  }

  void _greet({bool hop = true}) {
    final l10n = context.l10n;
    _tab == AuthTab.login
        ? say(l10n.nourLoginHello, mood: MascotMood.happy, hop: hop)
        : say(l10n.nourRegisterHello, mood: MascotMood.cheer, hop: hop);
  }

  void _sayPassword(bool hidden) {
    final l10n = context.l10n;
    hidden
        ? say(l10n.nourPasswordHidden, mood: MascotMood.idle)
        : say(l10n.nourPasswordShown, mood: MascotMood.wow, hop: true);
  }

  void _forgetTaken() {
    if (_takenEmail != null && _registerEmail.text.trim() != _takenEmail) {
      setState(() => _takenEmail = null);
    }
  }

  /// Nour greets the player by name once they pause typing it.
  void _onName() {
    _nameGreeting?.cancel();
    final name = _name.text.trim();
    if (name.length < 2) return;
    _nameGreeting = Timer(const Duration(milliseconds: 700), () {
      if (mounted) say(context.l10n.nourNiceToMeet(name), mood: MascotMood.happy, hop: true);
    });
  }

  void _switchTab(AuthTab tab) {
    if (tab == _tab || _busy) return;
    if (tab == AuthTab.register) {
      _registerEmail.text = _loginEmail.text;
    } else {
      _loginEmail.text = _registerEmail.text;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _tab = tab);
    ref.read(hapticsProvider).tap();
    play(Sfx.tap, volume: 0.5);
    _greet();
  }

  void _phoneTapped() {
    ref.read(hapticsProvider).light();
    say(context.l10n.nourPhoneSoon, mood: MascotMood.oops, hop: true);
  }

  /// A guest making an account keeps their id and everything on it.
  bool get _claimsGuest => inAuthUpgrade(context) && ref.read(authControllerProvider).isGuest;

  Future<void> _login() async {
    final l10n = context.l10n;
    setState(() {
      _loginSubmitted = true;
      _loginError = null;
    });
    if (!(_loginForm.currentState?.validate() ?? false)) return stageFail(l10n.nourFixFields);
    setState(() => _busy = true);
    say(l10n.nourChecking, mood: MascotMood.thinking);
    try {
      final result = await ref
          .read(authControllerProvider.notifier)
          .login(email: _loginEmail.text.trim(), password: _loginPassword.text);
      TextInput.finishAutofillContext();
      if (!mounted) return;
      if (result is RequiresVerification) {
        say(l10n.nourCode, mood: MascotMood.thinking);
        unawaited(context.push(authLocation(context, Routes.otp, email: result.email)));
      } else {
        stageCelebrate(l10n.nourLetsGo);
      }
    } catch (e) {
      if (mounted) {
        stageFail(l10n.nourOops);
        setState(() => _loginError = describeError(context, e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _register() async {
    final l10n = context.l10n;
    setState(() => _registerSubmitted = true);
    if (!(_registerForm.currentState?.validate() ?? false)) return stageFail(l10n.nourFixFields);
    final auth = ref.read(authControllerProvider.notifier);
    final name = _name.text.trim();
    final email = _registerEmail.text.trim();
    final claim = _claimsGuest;
    _nameGreeting?.cancel();
    setState(() => _busy = true);
    say(l10n.nourChecking, mood: MascotMood.thinking);
    try {
      final result = claim
          ? await auth.upgradeGuest(name: name, email: email, password: _registerPassword.text)
          : await auth.register(name: name, email: email, password: _registerPassword.text);
      TextInput.finishAutofillContext();
      if (result != null && mounted) {
        say(l10n.nourCode, mood: MascotMood.cheer, hop: true);
        unawaited(
          context.push(
            authLocation(
              context,
              claim ? '${Routes.otp}?claim=1' : Routes.otp,
              email: result.email,
            ),
          ),
        );
      }
    } on ApiHttpError catch (e) {
      if (!mounted) return;
      stageFail(l10n.nourOops);
      if (e.code == ErrorCodes.emailAlreadyRegistered) {
        setState(() => _takenEmail = email);
      } else {
        showError(context, e);
      }
    } catch (e) {
      if (mounted) {
        stageFail(l10n.nourOops);
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final upgrade = inAuthUpgrade(context);
    final guest = upgrade && ref.watch(authControllerProvider.select((s) => s.isGuest));
    // A guest logging in leaves the guest behind; one signing up keeps it. Say which first.
    final note = !guest
        ? null
        : _tab == AuthTab.login
        ? l10n.loginSwitchNote
        : l10n.registerKeepsProgress;
    final form = KeyedSubtree(
      key: ValueKey(_tab),
      child: _tab == AuthTab.login ? _loginBody(context) : _registerBody(context),
    );
    return AuthStage(
      buddy: buddy,
      cardShake: cardShake,
      doodles: doodles,
      jokes: jokes,
      onBuddyTap: onBuddyTap,
      children: [
        AuthTabToggle(
          labels: (l10n.login, l10n.register),
          index: _tab.index,
          onChanged: (i) => _switchTab(AuthTab.values[i]),
        ),
        const SizedBox(height: LammaSpace.md),
        AuthMethodSwitch(onPhoneTap: _phoneTapped),
        if (note != null) ...[
          const SizedBox(height: LammaSpace.md),
          Text(
            note,
            style: LammaType.bodySm.copyWith(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: LammaSpace.xl),
        if (context.motion.structure)
          AnimatedSize(
            duration: Motion.enter,
            curve: Motion.emphasized,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: Motion.base,
              layoutBuilder: (current, previous) =>
                  Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
              child: form,
            ),
          )
        else
          form,
      ],
    );
  }

  Widget _loginBody(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    return Form(
      key: _loginForm,
      autovalidateMode: _validateAfter(_loginSubmitted),
      // One group, so the keyboard offers the saved email and password together.
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _rows([
            LammaTextField(
              label: l10n.email,
              controller: _loginEmail,
              focusNode: _loginEmailFocus,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username, AutofillHints.email],
              validator: _validator(context, checkEmail),
              textDirection: TextDirection.ltr,
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _PasswordField(
                  label: l10n.password,
                  controller: _loginPassword,
                  focusNode: _loginPasswordFocus,
                  autofillHints: const [AutofillHints.password],
                  validator: _validator(context, checkLoginPassword),
                  onSubmitted: (_) => _login(),
                  onHiddenChanged: (hidden) {
                    _loginHidden = hidden;
                    _sayPassword(hidden);
                  },
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () =>
                        context.push(authLocation(context, Routes.forgot, email: _loginEmail.text)),
                    child: Text(
                      l10n.forgotPassword,
                      style: LammaType.labelLg.copyWith(color: c.saffronText),
                    ),
                  ),
                ),
              ],
            ),
            if (_loginError case final error?)
              Text(
                error,
                style: LammaType.bodyMd.copyWith(color: c.wrong),
                textAlign: TextAlign.center,
              ),
            LammaButton(label: l10n.login, loading: _busy, onPressed: _busy ? null : _login),
          ]),
        ),
      ),
    );
  }

  Widget _registerBody(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    return Form(
      key: _registerForm,
      autovalidateMode: _validateAfter(_registerSubmitted),
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _rows([
            LammaTextField(
              label: l10n.name,
              controller: _name,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              validator: _validator(context, checkName),
              maxLength: 60,
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LammaTextField(
                  label: l10n.email,
                  controller: _registerEmail,
                  focusNode: _registerEmailFocus,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.username, AutofillHints.email],
                  validator: _validator(context, checkEmail),
                  textDirection: TextDirection.ltr,
                ),
                if (_takenEmail != null)
                  Semantics(
                    liveRegion: true,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.emailTaken,
                            style: LammaType.labelMd.copyWith(color: c.wrong),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _switchTab(AuthTab.login),
                          child: Text(l10n.loginInstead),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _PasswordField(
                  label: l10n.password,
                  controller: _registerPassword,
                  focusNode: _registerPasswordFocus,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: _validator(context, checkNewPassword),
                  onSubmitted: (_) => _register(),
                  onHiddenChanged: (hidden) {
                    _registerHidden = hidden;
                    _sayPassword(hidden);
                  },
                ),
                const SizedBox(height: LammaSpace.sm),
                PasswordMeter(
                  controller: _registerPassword,
                  onStrong: () {
                    ref.read(hapticsProvider).light();
                    play(Sfx.correctShort, volume: 0.5);
                    say(l10n.nourPasswordStrong, mood: MascotMood.cheer, hop: true);
                  },
                ),
              ],
            ),
            LammaButton(
              label: l10n.register,
              icon: const Icon(LammaIcons.userAdd),
              loading: _busy,
              onPressed: _busy ? null : _register,
            ),
          ]),
        ),
      ),
    );
  }
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen>
    with AuthStageReactions<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail ?? '');
  bool _busy = false;
  bool _submitted = false;
  bool _greeted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_greeted) return;
    _greeted = true;
    say(context.l10n.nourForgot, mood: MascotMood.thinking);
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    setState(() => _submitted = true);
    if (!(_form.currentState?.validate() ?? false)) return stageFail(l10n.nourFixFields);
    final email = _email.text.trim();
    setState(() => _busy = true);
    say(l10n.nourChecking, mood: MascotMood.thinking);
    try {
      await ref.read(authControllerProvider.notifier).forgotPassword(email);
      if (mounted) {
        showToast(context, context.l10n.resetSent);
        context.pushReplacement(authLocation(context, Routes.reset, email: email));
      }
    } catch (e) {
      if (mounted) {
        stageFail(l10n.nourOops);
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuthStage(
      buddy: buddy,
      cardShake: cardShake,
      doodles: doodles,
      jokes: jokes,
      onBuddyTap: onBuddyTap,
      children: [
        AuthCardTitle(title: l10n.forgotPassword),
        const SizedBox(height: LammaSpace.xl),
        Form(
          key: _form,
          autovalidateMode: _validateAfter(_submitted),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _rows([
                LammaTextField(
                  label: l10n.email,
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.username, AutofillHints.email],
                  validator: _validator(context, checkEmail),
                  textDirection: TextDirection.ltr,
                  autofocus: true,
                  onSubmitted: (_) => _submit(),
                ),
                LammaButton(
                  label: l10n.sendResetCode,
                  icon: const Icon(LammaIcons.send),
                  loading: _busy,
                  onPressed: _busy ? null : _submit,
                ),
              ]),
            ),
          ),
        ),
      ],
    );
  }
}

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({required this.email, super.key});

  final String email;

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen>
    with AuthStageReactions<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _submitted = false;
  bool _greeted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_greeted) return;
    _greeted = true;
    say(context.l10n.nourCode, mood: MascotMood.thinking);
  }

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    setState(() => _submitted = true);
    if (!(_form.currentState?.validate() ?? false)) return stageFail(l10n.nourFixFields);
    setState(() => _busy = true);
    say(l10n.nourChecking, mood: MascotMood.thinking);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .resetPassword(email: widget.email, code: _code.text.trim(), password: _password.text);
      TextInput.finishAutofillContext();
      if (!mounted) return;
      // In the guest sign-in flow, login is still under this screen; going
      // to it would drop the screen the guest started from.
      if (inAuthUpgrade(context)) {
        context.pop();
      } else {
        context.go(authLocation(context, Routes.login, email: widget.email));
      }
    } catch (e) {
      if (mounted) {
        stageFail(l10n.nourOops);
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuthStage(
      buddy: buddy,
      cardShake: cardShake,
      doodles: doodles,
      jokes: jokes,
      onBuddyTap: onBuddyTap,
      children: [
        AuthCardTitle(title: l10n.resetTitle, subtitle: l10n.resetBody),
        const SizedBox(height: LammaSpace.xl),
        Form(
          key: _form,
          autovalidateMode: _validateAfter(_submitted),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _rows([
                LammaTextField(
                  label: l10n.resetCode,
                  controller: _code,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  validator: _validator(context, checkCode),
                  textDirection: TextDirection.ltr,
                  maxLength: 6,
                  inputFormatters: [
                    const AsciiDigitsFormatter(),
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  autofocus: true,
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _PasswordField(
                      label: l10n.newPassword,
                      controller: _password,
                      autofillHints: const [AutofillHints.newPassword],
                      validator: _validator(context, checkNewPassword),
                      onSubmitted: (_) => _submit(),
                      onHiddenChanged: (hidden) => hidden
                          ? say(l10n.nourPasswordHidden, mood: MascotMood.idle)
                          : say(l10n.nourPasswordShown, mood: MascotMood.wow, hop: true),
                    ),
                    const SizedBox(height: LammaSpace.sm),
                    PasswordMeter(
                      controller: _password,
                      onStrong: () =>
                          say(l10n.nourPasswordStrong, mood: MascotMood.cheer, hop: true),
                    ),
                  ],
                ),
                LammaButton(label: l10n.save, loading: _busy, onPressed: _busy ? null : _submit),
              ]),
            ),
          ),
        ),
        const SizedBox(height: LammaSpace.md),
        ResendCodeButton(
          onResend: () => ref.read(authControllerProvider.notifier).forgotPassword(widget.email),
        ),
      ],
    );
  }
}
