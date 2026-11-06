import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../network/api_exception.dart';
import '../network/error_codes.dart';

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
    ApiHttpError(:final envelope) when envelope.message.isNotEmpty => envelope.message,
    ApiHttpError() => l10n.errorGeneric,
    ApiNetworkError() => l10n.errorNetwork,
    ApiTimeout() => l10n.errorTimeout,
    ApiCancelled() => '',
    ApiParseError() => l10n.errorGeneric,
    _ => l10n.errorGeneric,
  };
}

/// Floating snackbar with the localized message; silent for cancellations
/// and flag-off codes (those hide their entry point instead).
void showError(BuildContext context, Object error) {
  if (error is ApiHttpError && error.isFlagOff) return;
  final text = describeError(context, error);
  if (text.isEmpty) return;
  ScaffoldMessenger.maybeOf(context)
    ?..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
}

void showToast(BuildContext context, String text) {
  ScaffoldMessenger.maybeOf(context)
    ?..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
}
