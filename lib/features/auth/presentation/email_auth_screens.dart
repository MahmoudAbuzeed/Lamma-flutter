import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/auth/auth_state.dart';
import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import 'auth_upgrade.dart';

String? _emailValidator(String? v) => (v == null || !v.contains('@') || v.length < 5) ? '' : null;
String? _passwordValidator(String? v) => (v == null || v.length < 8) ? '' : null;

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
    );
  }
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      final result = await ref
          .read(authControllerProvider.notifier)
          .login(email: _email.text.trim(), password: _password.text);
      if (result is RequiresVerification && mounted) {
        unawaited(
          context.push(
            keepAuthUpgrade(context, '${Routes.otp}?email=${Uri.encodeComponent(result.email)}'),
          ),
        );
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
    return Form(
      key: _form,
      child: _AuthFormScaffold(
        title: l10n.login,
        children: [
          LammaTextField(
            label: l10n.email,
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            validator: _emailValidator,
            textDirection: TextDirection.ltr,
            autofocus: true,
          ),
          LammaTextField(
            label: l10n.password,
            controller: _password,
            obscure: true,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            validator: _passwordValidator,
            textDirection: TextDirection.ltr,
            onSubmitted: (_) => _submit(),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: () => context.push(keepAuthUpgrade(context, Routes.forgot)),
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
              Text(l10n.noAccountYet, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
              TextButton(
                onPressed: () => context.pushReplacement(keepAuthUpgrade(context, Routes.register)),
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
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      final result = await ref
          .read(authControllerProvider.notifier)
          .register(name: _name.text.trim(), email: _email.text.trim(), password: _password.text);
      if (result is RequiresVerification && mounted) {
        unawaited(
          context.push(
            keepAuthUpgrade(context, '${Routes.otp}?email=${Uri.encodeComponent(result.email)}'),
          ),
        );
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
    return Form(
      key: _form,
      child: _AuthFormScaffold(
        title: l10n.register,
        mood: MascotMood.happy,
        children: [
          LammaTextField(
            label: l10n.name,
            controller: _name,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            validator: (v) => (v == null || v.trim().length < 2) ? '' : null,
            autofocus: true,
          ),
          LammaTextField(
            label: l10n.email,
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            validator: _emailValidator,
            textDirection: TextDirection.ltr,
          ),
          LammaTextField(
            label: l10n.password,
            controller: _password,
            obscure: true,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            validator: _passwordValidator,
            textDirection: TextDirection.ltr,
            onSubmitted: (_) => _submit(),
          ),
          LammaButton(label: l10n.register, loading: _busy, onPressed: _busy ? null : _submit),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(l10n.haveAccount, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
              TextButton(
                onPressed: () => context.pushReplacement(keepAuthUpgrade(context, Routes.login)),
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
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _email = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (_emailValidator(email) != null) return;
    setState(() => _busy = true);
    try {
      await ref.read(authControllerProvider.notifier).forgotPassword(email);
      if (mounted) {
        showToast(context, context.l10n.resetSent);
        context.pushReplacement(
          keepAuthUpgrade(context, '${Routes.reset}?email=${Uri.encodeComponent(email)}'),
        );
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
    return _AuthFormScaffold(
      title: l10n.forgotPassword,
      mood: MascotMood.thinking,
      children: [
        LammaTextField(
          label: l10n.email,
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          autofocus: true,
          onSubmitted: (_) => _submit(),
        ),
        LammaButton(label: l10n.sendResetCode, loading: _busy, onPressed: _busy ? null : _submit),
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

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_code.text.trim().length < 4 || _passwordValidator(_password.text) != null) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .resetPassword(email: widget.email, code: _code.text.trim(), password: _password.text);
      if (!mounted) return;
      // In the guest sign-in flow, login is still under this screen; going
      // to it would drop the screen the guest started from.
      if (inAuthUpgrade(context)) {
        context.pop();
      } else {
        context.go(Routes.login);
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
    return _AuthFormScaffold(
      title: l10n.resetTitle,
      subtitle: l10n.resetBody,
      children: [
        LammaTextField(
          label: l10n.resetCode,
          controller: _code,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          autofocus: true,
        ),
        LammaTextField(
          label: l10n.newPassword,
          controller: _password,
          obscure: true,
          textDirection: TextDirection.ltr,
          onSubmitted: (_) => _submit(),
        ),
        LammaButton(label: l10n.save, loading: _busy, onPressed: _busy ? null : _submit),
      ],
    );
  }
}
