import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart' show GoogleSignInException;

import '../auth/social_sign_in.dart';
import '../l10n/l10n.dart';
import '../media/media_upload_exception.dart';
import '../network/api_exception.dart';
import '../network/error_codes.dart';
import '../router/routes.dart';

/// Turns an exception into the text to show. Server messages are already
/// localized; transport failures get our own copy.
String describeError(BuildContext context, Object error) {
  final l10n = context.l10n;
  return switch (error) {
    ApiHttpError(:final envelope) when envelope.code == ErrorCodes.rateLimited => l10n.rateLimited,
    ApiHttpError(:final envelope) when envelope.code == ErrorCodes.sessionSignedOut =>
      l10n.sessionSignedOut,
    ApiHttpError(:final envelope) when envelope.code == ErrorCodes.otpLocked => l10n.accountLocked(
      (envelope.params?['mins'] as num?)?.toInt() ?? 15,
    ),
    ApiHttpError(:final envelope) when envelope.code == ErrorCodes.guestRestricted =>
      l10n.gateTitle,
    // The server's line names the paid plan, which an account the store is closed to
    // is never shown.
    ApiHttpError(:final envelope) when envelope.code == ErrorCodes.premiumRequired =>
      l10n.premiumLockedLine,
    ApiHttpError(:final envelope) when envelope.message.isNotEmpty => envelope.message,
    ApiHttpError() => l10n.errorGeneric,
    ApiNetworkError() => l10n.errorNetwork,
    ApiTimeout() => l10n.errorTimeout,
    ApiCancelled() => '',
    ApiParseError() => l10n.errorGeneric,
    GoogleSignInUnfinished() || GoogleSignInException() => l10n.googleSignInUnfinished,
    MediaUploadException(:final failure) => switch (failure) {
      MediaUploadFailure.rejected => l10n.uploadRejected,
      MediaUploadFailure.failed => l10n.uploadFailed,
      MediaUploadFailure.timeout => l10n.uploadTimeout,
    },
    _ => l10n.errorGeneric,
  };
}

/// Floating snackbar with the localized message; silent for cancellations
/// and flag-off codes (those hide their entry point instead).
///
/// An action the server keeps for accounts offers the way to sign in. Actions
/// that are known to need an account ask before the call (`ensureAccount`);
/// this covers the ones nobody listed.
void showError(BuildContext context, Object error) {
  if (error is ApiHttpError && error.isFlagOff) return;
  final text = describeError(context, error);
  if (text.isEmpty) return;
  if (error is ApiHttpError && error.code == ErrorCodes.guestRestricted) {
    final router = GoRouter.maybeOf(context);
    showActionToast(
      context,
      text,
      actionLabel: context.l10n.signIn,
      onAction: () => router?.push(Routes.authUpgrade),
    );
    return;
  }
  showToast(context, text);
}

void showToast(BuildContext context, String text) {
  ScaffoldMessenger.maybeOf(context)
    ?..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// A toast with one thing to do about it.
void showActionToast(
  BuildContext context,
  String text, {
  required String actionLabel,
  required VoidCallback onAction,
}) {
  ScaffoldMessenger.maybeOf(context)
    ?..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        action: SnackBarAction(label: actionLabel, onPressed: onAction),
      ),
    );
}
