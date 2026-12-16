import 'package:flutter/services.dart';

import '../../../core/router/deep_links.dart';
import '../../../core/router/routes.dart';

/// A room code typed today: six digits (contracts 0.37.0).
final _digitCode = RegExp(r'^[0-9]{6}$');

/// A room made before 0.37.0 keeps its six letters and digits (`XQ9BU4`).
final _oldCode = RegExp(r'^[A-Za-z0-9]{6}$');

bool _looksLikeLink(String text) => text.contains('/') || text.contains(':');

/// Where the party side's code field leads: the room of a code, or the
/// room of a pasted invite link (which keeps its invite code). Null while
/// the text is neither, which keeps «ادخل» disabled.
String? roomJoinPath(String input) {
  final raw = input.trim();
  if (raw.isEmpty) return null;
  if (_looksLikeLink(raw)) {
    final uri = Uri.tryParse(raw);
    final path = uri == null ? null : DeepLinks.pathFor(uri);
    return path != null && path.startsWith('/r/') ? path : null;
  }
  if (_digitCode.hasMatch(raw) || _oldCode.hasMatch(raw)) {
    return Routes.roomByCode(raw.toUpperCase());
  }
  return null;
}

/// The code field takes digits, at most six. Put it after [AsciiDigitsFormatter],
/// so an Arabic keyboard's digits arrive as 0-9 first. A pasted invite link
/// goes through as it is, and so does a pasted letter code of a room made
/// before codes were digits.
class RoomCodeFormatter extends TextInputFormatter {
  const RoomCodeFormatter();

  static final _digits = FilteringTextInputFormatter.digitsOnly;
  static final _six = LengthLimitingTextInputFormatter(6);

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text.trim();
    if (_looksLikeLink(text)) return newValue;
    final pasted = newValue.text.length - oldValue.text.length > 1;
    if (pasted && _oldCode.hasMatch(text) && !_digitCode.hasMatch(text)) {
      return TextEditingValue(
        text: text.toUpperCase(),
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    return _six.formatEditUpdate(oldValue, _digits.formatEditUpdate(oldValue, newValue));
  }
}
