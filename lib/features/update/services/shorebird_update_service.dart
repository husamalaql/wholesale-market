import 'package:shorebird_code_push/shorebird_code_push.dart';

/// واجهة التعامل مع فحص وتنزيل تحديثات Dart بواسطة Shorebird.
class ShorebirdUpdateService {
  ShorebirdUpdateService({ShorebirdUpdater? updater})
      : _updater = updater ?? ShorebirdUpdater();

  final ShorebirdUpdater _updater;

  Future<UpdateStatus> checkForUpdate() => _updater.checkForUpdate();
  Future<void> downloadUpdate() => _updater.update();
}
