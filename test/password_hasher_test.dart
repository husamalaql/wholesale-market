import 'package:flutter_test/flutter_test.dart';
import 'package:wholesale_market/features/auth/services/password_hasher.dart';

void main() {
  group('PasswordHasher', () {
    test('يتحقق من كلمة المرور الصحيحة ويرفض الخاطئة', () async {
      final hasher = PasswordHasher();
      final digest = await hasher.hash('4826');

      expect(
        await hasher.verify(
          password: '4826',
          encodedHash: digest.hash,
          encodedSalt: digest.salt,
        ),
        isTrue,
      );
      expect(
        await hasher.verify(
          password: '4827',
          encodedHash: digest.hash,
          encodedSalt: digest.salt,
        ),
        isFalse,
      );
    });

    test('ينشئ ملحاً مختلفاً لكل كلمة مرور محفوظة', () async {
      final hasher = PasswordHasher();
      final first = await hasher.hash('password');
      final second = await hasher.hash('password');
      expect(first.salt, isNot(second.salt));
      expect(first.hash, isNot(second.hash));
    });
  });
}
