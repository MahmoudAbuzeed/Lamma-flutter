import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Salted SHA-256 hex of a key, as delivered in `answerKeys.items[itemId]`.
String hashKey(String key, String salt) => sha256.convert(utf8.encode('$salt:$key')).toString();
