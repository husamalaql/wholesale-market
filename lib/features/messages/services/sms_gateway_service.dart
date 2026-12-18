import 'package:flutter/services.dart';

/// يرسل رسالة نصية عبر خدمة SMS الأصلية في Android باستخدام شريحة الجهاز.
class SmsGatewayService {
  static const _channel = MethodChannel('com.husam.wholesalemarket/sms');

  Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('requestSmsPermission') ?? false;

  Future<void> send({required String phone, required String message}) async {
    await _channel.invokeMethod<void>('sendSms', {
      'phone': phone,
      'message': message,
    });
  }
}
