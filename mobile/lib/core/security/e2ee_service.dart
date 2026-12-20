import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Client-side Zero-Knowledge End-to-End Encryption (AES-256-GCM + PBKDF2-SHA256).
/// Matches Web Crypto API (`web/src/lib/e2ee.ts`) byte-for-byte so encrypted vaults
/// synchronize across Android and Web without the server operator ever seeing plaintext.
class E2eeService {
  static const String verifyPlaintext = 'REPACK_KEY_OK';
  static const int pbkdf2Iterations = 100000;

  static final _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: pbkdf2Iterations,
    bits: 256,
  );

  static final _aesGcm = AesGcm.with256bits();
  static final _random = Random.secure();

  static String generateSaltBase64() {
    final bytes = Uint8List.fromList(List<int>.generate(16, (_) => _random.nextInt(256)));
    return base64Encode(bytes);
  }

  static Future<SecretKey> deriveMasterKey({
    required String passphrase,
    required String saltBase64,
  }) async {
    final salt = base64Decode(saltBase64);
    return _pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );
  }

  static Future<({String iv, String ciphertext})> encryptString({
    required String plaintext,
    required SecretKey key,
  }) async {
    final iv = Uint8List.fromList(List<int>.generate(12, (_) => _random.nextInt(256)));
    final secretBox = await _aesGcm.encrypt(
      utf8.encode(plaintext),
      secretKey: key,
      nonce: iv,
    );
    // Concatenate cipherText + 16-byte MAC tag to match WebCrypto AES-GCM output
    final combined = Uint8List(secretBox.cipherText.length + secretBox.mac.bytes.length)
      ..setAll(0, secretBox.cipherText)
      ..setAll(secretBox.cipherText.length, secretBox.mac.bytes);

    return (
      iv: base64Encode(iv),
      ciphertext: base64Encode(combined),
    );
  }

  static Future<String> decryptString({
    required String ivBase64,
    required String ciphertextBase64,
    required SecretKey key,
  }) async {
    final iv = base64Decode(ivBase64);
    final combined = base64Decode(ciphertextBase64);
    if (combined.length < 16) {
      throw const FormatException('Invalid AES-GCM ciphertext.');
    }
    final cipherLen = combined.length - 16;
    final cipherText = combined.sublist(0, cipherLen);
    final mac = Mac(combined.sublist(cipherLen));

    final plainBytes = await _aesGcm.decrypt(
      SecretBox(cipherText, nonce: iv, mac: mac),
      secretKey: key,
    );
    return utf8.decode(plainBytes);
  }

  static Future<String> createKeyVerifier(SecretKey key) async {
    final box = await encryptString(plaintext: verifyPlaintext, key: key);
    return jsonEncode({'iv': box.iv, 'ciphertext': box.ciphertext});
  }

  static Future<bool> verifyKeyAgainstVerifier({
    required SecretKey key,
    required String verifierJson,
  }) async {
    try {
      final map = jsonDecode(verifierJson) as Map<String, dynamic>;
      final dec = await decryptString(
        ivBase64: map['iv'] as String,
        ciphertextBase64: map['ciphertext'] as String,
        key: key,
      );
      return dec == verifyPlaintext;
    } catch (_) {
      return false;
    }
  }
}
