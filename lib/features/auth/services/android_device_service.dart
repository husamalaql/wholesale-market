import 'package:android_id/android_id.dart';

/// يقرأ معرّف Android الرسمي المستخدم لربط الحساب بهذا الجهاز.
class AndroidDeviceService {
  const AndroidDeviceService();

  static const AndroidId _androidId = AndroidId();

  Future<String> readAndroidId() async {
    final value = await _androidId.getId();
    if (value == null || value.trim().isEmpty) {
      throw StateError('تعذر الحصول على معرّف Android لهذا الجهاز');
    }
    return value;
  }
}
