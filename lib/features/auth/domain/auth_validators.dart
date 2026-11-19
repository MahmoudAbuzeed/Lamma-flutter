/// What is wrong with a sign-in field, for the screen to put into words.
enum AuthFieldProblem {
  required,
  emailInvalid,
  nameShort,
  passwordShort,
  passwordLetter,
  passwordDigit,
  codeInvalid,
}

final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
final _latinLetter = RegExp('[a-zA-Z]');
final _asciiDigit = RegExp('[0-9]');
final _sixDigits = RegExp(r'^[0-9]{6}$');

AuthFieldProblem? checkEmail(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return AuthFieldProblem.required;
  return _email.hasMatch(v) ? null : AuthFieldProblem.emailInvalid;
}

AuthFieldProblem? checkName(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return AuthFieldProblem.required;
  return v.length < 2 ? AuthFieldProblem.nameShort : null;
}

/// The server's rule for a password being chosen: 8 characters with a Latin
/// letter and an ASCII digit. Arabic letters and Arabic-Indic digits do not
/// count there, so they do not count here.
AuthFieldProblem? checkNewPassword(String? value) {
  final v = value ?? '';
  if (v.isEmpty) return AuthFieldProblem.required;
  if (v.length < 8) return AuthFieldProblem.passwordShort;
  if (!_latinLetter.hasMatch(v)) return AuthFieldProblem.passwordLetter;
  if (!_asciiDigit.hasMatch(v)) return AuthFieldProblem.passwordDigit;
  return null;
}

/// Logging in only needs something to send: an older password may not meet
/// today's rule, and the server is the judge of whether it is right.
AuthFieldProblem? checkLoginPassword(String? value) =>
    (value ?? '').isEmpty ? AuthFieldProblem.required : null;

AuthFieldProblem? checkCode(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return AuthFieldProblem.required;
  return _sixDigits.hasMatch(v) ? null : AuthFieldProblem.codeInvalid;
}
