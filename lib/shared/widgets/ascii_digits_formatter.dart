import 'package:flutter/services.dart';

/// Arabic-Indic (٠-٩) and Persian (۰-۹) digits as 0-9, and the Arabic decimal
/// separator (٫) as a point.
String toAsciiDigits(String s) {
  StringBuffer? out;
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    final ascii = switch (c) {
      >= 0x0660 && <= 0x0669 => 0x30 + (c - 0x0660),
      >= 0x06F0 && <= 0x06F9 => 0x30 + (c - 0x06F0),
      0x066B => 0x2E,
      _ => c,
    };
    if (ascii != c) out ??= StringBuffer(s.substring(0, i));
    out?.writeCharCode(ascii);
  }
  return out?.toString() ?? s;
}

/// Turns the digits an Arabic keyboard types into 0-9 as they are typed, so a
/// mailed code or a number reaches the server the way it was meant. Put it
/// before [FilteringTextInputFormatter.digitsOnly], which only lets 0-9 through.
class AsciiDigitsFormatter extends TextInputFormatter {
  const AsciiDigitsFormatter();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final folded = toAsciiDigits(newValue.text);
    // One code unit becomes one code unit, so the selection still fits.
    return identical(folded, newValue.text) ? newValue : newValue.copyWith(text: folded);
  }
}
