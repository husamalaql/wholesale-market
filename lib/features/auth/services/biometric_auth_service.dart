import 'package:local_auth/local_auth.dart';

/// يتحقق من توفر المصادقة الحيوية وينفذ نافذة التحقق الآمنة في Android.
class BiometricAuthService {
  BiometricAuthService({LocalAuthentication? authentication})
      : _authentication = authentication ?? LocalAuthentication();

  final LocalAuthentication _authentication;

  /// لا يسمح بتفعيل الدخول بالبصمة ما لم تكن هناك وسيلة حيوية مسجلة.
  Future<bool> isAvailable() async {
    try {
      final supported = await _authentication.isDeviceSupported();
      final canCheck = await _authentication.canCheckBiometrics;
      final biometrics = await _authentication.getAvailableBiometrics();
      return supported && canCheck && biometrics.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// يعرض مطالبة Android للتحقق الحيوي دون قبول رمز PIN بديلاً عنها.
  Future<bool> authenticate({required String reason}) async {
    try {
      if (!await isAvailable()) return false;
      return await _authentication.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }
}
