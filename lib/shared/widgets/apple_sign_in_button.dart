import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/theme.dart';
import 'lamma_button.dart';

/// Continue with Apple in black or white with the Apple logo, as App Review
/// expects of the button; Lamma's shape otherwise.
class AppleSignInButton extends StatelessWidget {
  const AppleSignInButton({super.key, this.onPressed, this.loading = false});

  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => LammaButton(
    label: context.l10n.signInWithApple,
    kind: LammaButtonKind.apple,
    icon: const Icon(LammaIcons.apple),
    loading: loading,
    onPressed: onPressed,
  );
}
