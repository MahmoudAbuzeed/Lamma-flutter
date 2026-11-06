import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/l10n/app_locale.dart';

/// Which digits the UI shows. Arabic-Indic for Arabic locales by default,
/// Western in English. Never applied to user-generated content, and the game
/// HUD (timer, score) always uses Western digits for parity with the server.
enum Numerals { arabic, western }

class NumeralsOverride extends Notifier<Numerals?> {
  @override
  Numerals? build() => null;

  void set(Numerals? value) => state = value;
}

final numeralsOverrideProvider = NotifierProvider<NumeralsOverride, Numerals?>(
  NumeralsOverride.new,
);

class NumeralFormatter {
  const NumeralFormatter(this.numerals);

  final Numerals numerals;

  static const _arabic = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];

  /// Formats an integer with grouping in the active digit set.
  String format(int value) {
    final s = NumberFormat.decimalPattern('en').format(value);
    return numerals == Numerals.arabic ? toArabicDigits(s) : s;
  }

  /// Converts ASCII digits in [s] to Arabic-Indic digits.
  static String toArabicDigits(String s) {
    final b = StringBuffer();
    for (final cu in s.codeUnits) {
      if (cu >= 0x30 && cu <= 0x39) {
        b.write(_arabic[cu - 0x30]);
      } else {
        b.writeCharCode(cu);
      }
    }
    return b.toString();
  }

  String compact(int value) {
    final s = NumberFormat.compact(locale: 'en').format(value);
    return numerals == Numerals.arabic ? toArabicDigits(s) : s;
  }
}

NumeralFormatter numeralsFor(AppLocale locale, Numerals? override) =>
    NumeralFormatter(override ?? (locale.isArabic ? Numerals.arabic : Numerals.western));
