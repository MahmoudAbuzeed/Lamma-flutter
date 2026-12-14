import 'package:flutter/widgets.dart';

import '../../../../core/auth/auth_repository.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';

/// The lines that say where a sign-in code goes, for the channel the server names.
/// A channel this build does not know, or none named yet, gets the line that names
/// no place.
class PhoneCodeWords {
  const PhoneCodeWords(this._l10n, this.channel);

  factory PhoneCodeWords.of(BuildContext context, String? channel) =>
      PhoneCodeWords(context.l10n, channel);

  final L10n _l10n;
  final String? channel;

  /// Under the number box, before a code is asked for.
  String get willSend => switch (channel) {
    PhoneCodeChannel.sms => _l10n.phoneViaSms,
    PhoneCodeChannel.whatsapp => _l10n.phoneViaWhatsApp,
    _ => _l10n.phoneViaCode,
  };

  IconData get icon => switch (channel) {
    PhoneCodeChannel.whatsapp => LammaIcons.whatsapp,
    _ => LammaIcons.chat,
  };

  /// The code screen's line; [phone] is already laid out for display.
  String sent(String phone) => switch (channel) {
    PhoneCodeChannel.sms => _l10n.phoneCodeBodySms(phone),
    PhoneCodeChannel.whatsapp => _l10n.phoneCodeBodyWhatsApp(phone),
    _ => _l10n.phoneCodeBody(phone),
  };

  /// Under the resend button, for a code that is slow to come.
  String get slowHint => switch (channel) {
    PhoneCodeChannel.sms => _l10n.phoneCodeHintSms,
    PhoneCodeChannel.whatsapp => _l10n.phoneCodeHint,
    _ => _l10n.phoneCodeHintAny,
  };

  /// Nour, once a code is on its way.
  String get nourSent => switch (channel) {
    PhoneCodeChannel.sms => _l10n.nourCodeSms,
    PhoneCodeChannel.whatsapp => _l10n.nourCodeWhatsApp,
    _ => _l10n.nourCodeAny,
  };
}
