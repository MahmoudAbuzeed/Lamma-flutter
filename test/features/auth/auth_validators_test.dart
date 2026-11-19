import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/auth/domain/auth_validators.dart';

void main() {
  test('email: required, then shaped like an address', () {
    expect(checkEmail(null), AuthFieldProblem.required);
    expect(checkEmail('   '), AuthFieldProblem.required);
    for (final bad in ['mona', 'mona@', '@test.local', 'mona@test', 'mo na@test.local']) {
      expect(checkEmail(bad), AuthFieldProblem.emailInvalid, reason: bad);
    }
    for (final ok in ['mona@test.local', '  mona.adel+quiz@mail.example.com  ']) {
      expect(checkEmail(ok), isNull, reason: ok);
    }
  });

  test('name: two characters after trimming, in any script', () {
    expect(checkName(''), AuthFieldProblem.required);
    expect(checkName(' م '), AuthFieldProblem.nameShort);
    expect(checkName('منى'), isNull);
    expect(checkName('Al'), isNull);
  });

  test('a new password meets the server rule, one problem at a time', () {
    expect(checkNewPassword(''), AuthFieldProblem.required);
    expect(checkNewPassword('abc12'), AuthFieldProblem.passwordShort);
    expect(checkNewPassword('12345678'), AuthFieldProblem.passwordLetter);
    expect(checkNewPassword('abcdefgh'), AuthFieldProblem.passwordDigit);
    expect(checkNewPassword('Passw0rd!'), isNull);
  });

  test('Arabic letters and Arabic-Indic digits do not satisfy the rule', () {
    // The server matches [a-zA-Z] and \d (ASCII) only.
    expect(checkNewPassword('كلمةسرية12'), AuthFieldProblem.passwordLetter);
    expect(checkNewPassword('password١٢٣'), AuthFieldProblem.passwordDigit);
  });

  test('logging in only needs a password to send', () {
    expect(checkLoginPassword(''), AuthFieldProblem.required);
    expect(checkLoginPassword('old'), isNull);
  });

  test('a code is six digits', () {
    expect(checkCode(''), AuthFieldProblem.required);
    for (final bad in ['12345', '1234567', '12a456', '١٢٣٤٥٦']) {
      expect(checkCode(bad), AuthFieldProblem.codeInvalid, reason: bad);
    }
    expect(checkCode(' 123456 '), isNull);
  });
}
