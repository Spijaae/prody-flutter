import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as c;
import 'package:cryptography/cryptography.dart';

/// Everything sent between paired devices is sealed with AES-256-GCM under a key the
/// two devices agreed on when pairing; a wrong key or a changed byte fails to open.
abstract final class SyncCrypto {
  static final _aes = AesGcm.with256bits();
  static final _rand = Random.secure();

  static List<int> randomBytes(int n) => List<int>.generate(n, (_) => _rand.nextInt(256));

  /// 6 digits, never starting with 0 (easier to read out).
  static String pairingCode() => '${100000 + _rand.nextInt(900000)}';

  /// Key used only during pairing, from the code shown on screen and a per-attempt nonce.
  static List<int> pairingKey(String code, String nonce) => c.sha256.convert(utf8.encode('prody-pair|$code|$nonce')).bytes;

  /// Proof that the other device typed the right code, without sending the code.
  static String proof(List<int> key, String deviceId) => base64.encode(c.Hmac(c.sha256, key).convert(utf8.encode('pair|$deviceId')).bytes);

  static Future<String> seal(List<int> key, String plain) async {
    final box = await _aes.encrypt(utf8.encode(plain), secretKey: SecretKey(key));
    return base64.encode(box.concatenation());
  }

  /// Throws when the key is wrong or the data was changed.
  static Future<String> open(List<int> key, String sealed) async {
    final box = SecretBox.fromConcatenation(base64.decode(sealed), nonceLength: 12, macLength: 16);
    return utf8.decode(await _aes.decrypt(box, secretKey: SecretKey(key)));
  }

  /// Constant-time compare for proofs.
  static bool same(String a, String b) {
    if (a.length != b.length) return false;
    var d = 0;
    for (var i = 0; i < a.length; i++) {
      d |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return d == 0;
  }
}
