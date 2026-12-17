import 'package:flutter/services.dart';

/// يقرأ معرّف Android مباشرة من إعدادات النظام عبر قناة المنصة.
class AndroidDeviceService {
  const AndroidDeviceService();

  static const MethodChannel _channel =
      MethodChannel('com.husam.wholesalemarket/device');

  Future<String> readAndroidId() async {
    final value = await _channel.invokeMethod<String>('getAndroidId');
    if (value == null || value.trim().isEmpty) {
      throw StateError('تعذر الحصول على معرّف Android لهذا الجهاز');
    }
    return value;
  }
}
