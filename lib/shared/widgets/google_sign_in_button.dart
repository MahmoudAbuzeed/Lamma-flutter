import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import 'lamma_button.dart';

/// Continue with Google in Google's own colours and with its G, as its
/// branding rules ask; Lamma's shape and press otherwise.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({super.key, this.onPressed, this.loading = false});

  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => LammaButton(
    label: context.l10n.signInWithGoogle,
    kind: LammaButtonKind.google,
    icon: Image.asset(
      'assets/images/google_g.png',
      width: 20,
      height: 20,
      excludeFromSemantics: true,
    ),
    loading: loading,
    onPressed: onPressed,
  );
}
