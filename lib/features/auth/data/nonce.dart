import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

String generateNonce() {
  final random = Random.secure();
  return base64UrlEncode(List.generate(32, (_) => random.nextInt(256)));
}

String hashNonce(String nonce) => sha256.convert(utf8.encode(nonce)).toString();
