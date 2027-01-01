/// A room's code as the Bluetooth service UUID that carries it from phone to phone.
///
/// An iPhone can broadcast a name and service UUIDs, and nothing else, so a UUID is the one thing
/// every pairing of iPhone and Android can both send and read. Ours is a fixed [prefix] and the six
/// digits as they are written: room 482913 is `…-D1F04B482913`.
///
/// Anyone can broadcast anything, so what is heard is only ever a code to ask the server about:
/// [codeIn] gives six digits or nothing.
abstract final class NearbyCode {
  /// Never change it: phones with an older Lamma would stop finding newer ones.
  static const String prefix = '6E1A6D4C-5B0E-4C37-9A52-D1F04B';

  static final _sixDigits = RegExp(r'^[0-9]{6}$');

  /// Null for the letter code of a room made before codes were digits: it is not broadcast.
  static String? uuidFor(String code) => _sixDigits.hasMatch(code) ? '$prefix$code' : null;

  static String? codeIn(String uuid) {
    if (!uuid.toUpperCase().startsWith(prefix)) return null;
    final code = uuid.substring(prefix.length);
    return _sixDigits.hasMatch(code) ? code : null;
  }
}
