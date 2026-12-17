import 'package:flutter/services.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

/// واجهة فحص تحديثات Shorebird وتنزيلها ثم إعادة تشغيل التطبيق لتفعيلها.
class ShorebirdUpdateService {
  ShorebirdUpdateService({ShorebirdUpdater? updater})
      : _updater = updater ?? ShorebirdUpdater();

  static const MethodChannel _platformChannel =
      MethodChannel('com.husam.wholesalemarket/device');

  final ShorebirdUpdater _updater;

  Future<UpdateStatus> checkForUpdate() => _updater.checkForUpdate();

  /// يثبت تحديث Dart ثم يطلب من Android إعادة تشغيل عملية التطبيق.
  Future<void> downloadUpdateAndRestart() async {
    await _updater.update();
    await _platformChannel.invokeMethod<void>('restartApp');
  }
}
