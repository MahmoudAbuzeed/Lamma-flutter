import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Unsalted SHA-256 hex of a string (the PICTURE_BOX media shuffle key).
String sha256Hex(String value) => sha256.convert(utf8.encode(value)).toString();
