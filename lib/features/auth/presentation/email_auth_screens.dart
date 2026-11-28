import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/auth_validators.dart';
import 'auth_upgrade.dart';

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

class _AuthFormScaffold extends StatelessWidget {
  const _AuthFormScaffold({
    required this.title,
    required this.children,
    this.subtitle,
    this.mood = MascotMood.idle,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final MascotMood mood;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return LammaScaffold(
      appBar: const LammaAppBar(),
      body: SafeArea(
        top: false,
        // One group, so the keyboard offers the saved email and password together
        // and the system can offer to save a new pair.
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              LammaSpace.xl,
              LammaSpace.sm,
              LammaSpace.xl,
              LammaSpace.xxl,
            ),
            children: [
              Center(
                child: Hero(
                  tag: 'mascot',
                  child: Mascot(size: 96, mood: mood),
                ),
              ),
              const SizedBox(height: LammaSpace.md),
              Text(
                title,
                style: LammaType.displayLg.copyWith(color: c.textPrimary),
                textAlign: TextAlign.center,
              ),
              if (subtitle != null) ...[
                const SizedBox(height: LammaSpace.sm),
                Text(
                  subtitle!,
                  style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: LammaSpace.xl),
              for (final (i, w) in children.indexed)
                StaggerIn(
                  index: i,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: LammaSpace.lg),
                    child: w,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A password box with a way to check what was typed.
class _PasswordField extends StatefulWidget {
  const _PasswordField({
    required this.label,
    required this.controller,
    required this.validator,
    required this.autofillHints,
    this.helper,
    this.autofocus = false,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final FormFieldValidator<String> validator;
  final Iterable<String> autofillHints;
  final String? helper;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LammaTextField(
      label: widget.label,
      controller: widget.controller,
      obscure: _hidden,
      helper: widget.helper,
      autofocus: widget.autofocus,
      textInputAction: TextInputAction.done,
      autofillHints: widget.autofillHints,
      validator: widget.validator,
      textDirection: TextDirection.ltr,
      onSubmitted: widget.onSubmitted,
      suffix: IconButton(
        tooltip: _hidden ? l10n.showPassword : l10n.hidePassword,
        onPressed: () => setState(() => _hidden = !_hidden),
        icon: Icon(
          _hidden ? LammaIcons.eye : LammaIcons.eyeOff,
          size: LammaIconSize.md,
          color: context.colors.textSecondary,
        ),
      ),
    );
  }
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.initialEmail});

  /// Typed on the screen the player came from.
  final String? initialEmail;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail ?? '');
  final _password = TextEditingController();

  /// The email came with the player, so the cursor starts on the password.
  late final _hasEmail = (widget.initialEmail ?? '').isNotEmpty;
  bool _busy = false;
  bool _submitted = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      final result = await ref
          .read(authControllerProvider.notifier)
          .login(email: _email.text.trim(), password: _password.text);
      TextInput.finishAutofillContext();
      if (result is RequiresVerification && mounted) {
        unawaited(context.push(authLocation(context, Routes.otp, email: result.email)));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    // A guest logging in leaves the guest behind; say so before they do.
    final leavesGuest =
        inAuthUpgrade(context) && ref.watch(authControllerProvider.select((s) => s.isGuest));
    return Form(
      key: _form,
      autovalidateMode: _validateAfter(_submitted),
      child: _AuthFormScaffold(
        title: l10n.login,
        subtitle: leavesGuest ? l10n.loginSwitchNote : null,
        children: [
          LammaTextField(
            label: l10n.email,
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username, AutofillHints.email],
            validator: _validator(context, checkEmail),
            textDirection: TextDirection.ltr,
            autofocus: !_hasEmail,
          ),
          _PasswordField(
            label: l10n.password,
            controller: _password,
            autofillHints: const [AutofillHints.password],
            validator: _validator(context, checkLoginPassword),
            autofocus: _hasEmail,
            onSubmitted: (_) => _submit(),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: () =>
                  context.push(authLocation(context, Routes.forgot, email: _email.text)),
              child: Text(
                l10n.forgotPassword,
                style: LammaType.labelLg.copyWith(color: c.saffronText),
              ),
            ),
          ),
          LammaButton(label: l10n.login, loading: _busy, onPressed: _busy ? null : _submit),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  l10n.noAccountYet,
                  style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                ),
              ),
              TextButton(
                onPressed: () => context.pushReplacement(
                  authLocation(context, Routes.register, email: _email.text),
                ),
                child: Text(l10n.register),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  late final _email = TextEditingController(text: widget.initialEmail ?? '');
  final _password = TextEditingController();
  bool _busy = false;
  bool _submitted = false;

  /// The address the server said already has an account, until it is edited.
  String? _takenEmail;

  @override
  void initState() {
    super.initState();
    _email.addListener(_forgetTaken);
  }

  void _forgetTaken() {
    if (_takenEmail != null && _email.text.trim() != _takenEmail) {
      setState(() => _takenEmail = null);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// A guest making an account keeps their id and everything on it.
  bool get _claimsGuest => inAuthUpgrade(context) && ref.read(authControllerProvider).isGuest;

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (!(_form.currentState?.validate() ?? false)) return;
    final auth = ref.read(authControllerProvider.notifier);
    final name = _name.text.trim();
    final email = _email.text.trim();
    final claim = _claimsGuest;
    setState(() => _busy = true);
    try {
      final result = claim
          ? await auth.upgradeGuest(name: name, email: email, password: _password.text)
          : await auth.register(name: name, email: email, password: _password.text);
      TextInput.finishAutofillContext();
      if (result != null && mounted) {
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
      if (e.code == ErrorCodes.emailAlreadyRegistered) {
        setState(() => _takenEmail = email);
      } else {
        showError(context, e);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final claim =
        inAuthUpgrade(context) && ref.watch(authControllerProvider.select((s) => s.isGuest));
    return Form(
      key: _form,
      autovalidateMode: _validateAfter(_submitted),
      child: _AuthFormScaffold(
        title: l10n.register,
        subtitle: claim ? l10n.registerKeepsProgress : null,
        mood: MascotMood.happy,
        children: [
          LammaTextField(
            label: l10n.name,
            controller: _name,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            validator: _validator(context, checkName),
            maxLength: 60,
            autofocus: true,
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LammaTextField(
                label: l10n.email,
                controller: _email,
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
                        onPressed: () => context.pushReplacement(
                          authLocation(context, Routes.login, email: _email.text),
                        ),
                        child: Text(l10n.loginInstead),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          _PasswordField(
            label: l10n.password,
            controller: _password,
            helper: l10n.passwordRule,
            autofillHints: const [AutofillHints.newPassword],
            validator: _validator(context, checkNewPassword),
            onSubmitted: (_) => _submit(),
          ),
          LammaButton(label: l10n.register, loading: _busy, onPressed: _busy ? null : _submit),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  l10n.haveAccount,
                  style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                ),
              ),
              TextButton(
                onPressed: () => context.pushReplacement(
                  authLocation(context, Routes.login, email: _email.text),
                ),
                child: Text(l10n.login),
              ),
            ],
          ),
        ],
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

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail ?? '');
  bool _busy = false;
  bool _submitted = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (!(_form.currentState?.validate() ?? false)) return;
    final email = _email.text.trim();
    setState(() => _busy = true);
    try {
      await ref.read(authControllerProvider.notifier).forgotPassword(email);
      if (mounted) {
        showToast(context, context.l10n.resetSent);
        context.pushReplacement(authLocation(context, Routes.reset, email: email));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Form(
      key: _form,
      autovalidateMode: _validateAfter(_submitted),
      child: _AuthFormScaffold(
        title: l10n.forgotPassword,
        mood: MascotMood.thinking,
        children: [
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
          LammaButton(label: l10n.sendResetCode, loading: _busy, onPressed: _busy ? null : _submit),
        ],
      ),
    );
  }
}

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({required this.email, super.key});

  final String email;

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _submitted = false;

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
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
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Form(
      key: _form,
      autovalidateMode: _validateAfter(_submitted),
      child: _AuthFormScaffold(
        title: l10n.resetTitle,
        subtitle: l10n.resetBody,
        children: [
          LammaTextField(
            label: l10n.resetCode,
            controller: _code,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.oneTimeCode],
            validator: _validator(context, checkCode),
            textDirection: TextDirection.ltr,
            maxLength: 6,
            inputFormatters: [const AsciiDigitsFormatter(), FilteringTextInputFormatter.digitsOnly],
            autofocus: true,
          ),
          _PasswordField(
            label: l10n.newPassword,
            controller: _password,
            helper: l10n.passwordRule,
            autofillHints: const [AutofillHints.newPassword],
            validator: _validator(context, checkNewPassword),
            onSubmitted: (_) => _submit(),
          ),
          LammaButton(label: l10n.save, loading: _busy, onPressed: _busy ? null : _submit),
        ],
      ),
    );
  }
}
