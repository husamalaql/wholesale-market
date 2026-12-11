import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

/// ينشئ تجزئة بطيئة مع ملح عشوائي حتى لا تحفظ كلمة المرور كنص صريح.
class PasswordHasher {
  PasswordHasher();

  final Pbkdf2 _algorithm = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 120000,
    bits: 256,
  );

  Future<PasswordDigest> hash(String password) async {
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final key = await _algorithm.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    return PasswordDigest(
      hash: base64Encode(await key.extractBytes()),
      salt: base64Encode(salt),
    );
  }

  Future<bool> verify({
    required String password,
    required String encodedHash,
    required String encodedSalt,
  }) async {
    try {
      final salt = base64Decode(encodedSalt);
      final expected = base64Decode(encodedHash);
      final key = await _algorithm.deriveKey(
        secretKey: SecretKey(utf8.encode(password)),
        nonce: salt,
      );
      final actual = await key.extractBytes();
      if (actual.length != expected.length) return false;
      var difference = 0;
      for (var index = 0; index < actual.length; index++) {
        difference |= actual[index] ^ expected[index];
      }
      return difference == 0;
    } catch (_) {
      return false;
    }
  }
}

/// يحمل التجزئة والملح اللذين يحفظان في قاعدة البيانات.
class PasswordDigest {
  const PasswordDigest({required this.hash, required this.salt});

  final String hash;
  final String salt;
}
