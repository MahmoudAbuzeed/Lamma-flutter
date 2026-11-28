import 'dart:convert';

import 'package:crypto/crypto.dart';

/// The work the server asks of a new email sign-up (handoff §3, "Anti-bot"):
/// find the number whose SHA-256 with [salt] is [challenge].
class PowChallenge {
  const PowChallenge({
    required this.algorithm,
    required this.challenge,
    required this.salt,
    required this.maxNumber,
    required this.signature,
  });

  /// Null when the server asks for no proof (`{ enabled: false }`).
  static PowChallenge? parse(Map<String, dynamic> json) {
    final c = json['challenge'];
    if (json['enabled'] != true || c is! Map<String, dynamic>) return null;
    return PowChallenge(
      algorithm: c['algorithm'] as String? ?? 'SHA-256',
      challenge: c['challenge'] as String? ?? '',
      salt: c['salt'] as String? ?? '',
      maxNumber: (c['maxnumber'] as num?)?.toInt() ?? 0,
      signature: c['signature'] as String? ?? '',
    );
  }

  final String algorithm;
  final String challenge;
  final String salt;
  final int maxNumber;
  final String signature;
}

/// The `powSolution` to send with `register`, or null when no number up to
/// [PowChallenge.maxNumber] fits (the server then answers `POW_FAILED`).
///
/// Top-level so it can run in an isolate: the search is up to
/// [PowChallenge.maxNumber] hashes.
String? solvePow(PowChallenge c) {
  for (var n = 0; n <= c.maxNumber; n++) {
    if (sha256.convert(utf8.encode('${c.salt}$n')).toString() != c.challenge) continue;
    return base64.encode(
      utf8.encode(
        jsonEncode({
          'algorithm': c.algorithm,
          'challenge': c.challenge,
          'number': n,
          'salt': c.salt,
          'signature': c.signature,
        }),
      ),
    );
  }
  return null;
}
