import 'package:flutter/material.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

import '../../../core/constants/app_version.dart';
import '../../../core/theme/app_colors.dart';
import '../models/update_manifest.dart';
import '../services/github_update_service.dart';
import '../services/shorebird_update_service.dart';

enum UpdateUiState {
  idle, checking, patchAvailable, apkAvailable, downloading, updated, upToDate, error
}

/// يدير حالة التحديث ويفصل منطق العرض عن خدمات التحديث.
class UpdateViewModel extends ChangeNotifier {
  UpdateViewModel({
    required ShorebirdUpdateService shorebirdService,
    required GitHubUpdateService githubService,
  })  : _shorebirdService = shorebirdService,
        _githubService = githubService;

  final ShorebirdUpdateService _shorebirdService;
  final GitHubUpdateService _githubService;

  UpdateUiState _state = UpdateUiState.idle;
  UpdateManifest? _apkManifest;
  String? _errorMessage;

  UpdateUiState get state => _state;
  UpdateManifest? get apkManifest => _apkManifest;
  String? get errorMessage => _errorMessage;
  String get version => AppVersion.current;
  bool get isBusy =>
      _state == UpdateUiState.checking || _state == UpdateUiState.downloading;

  String get buttonLabel {
    switch (_state) {
      case UpdateUiState.checking: return 'جار البحث عن تحديث';
      case UpdateUiState.patchAvailable:
      case UpdateUiState.apkAvailable: return 'تطبيق التحديث';
      case UpdateUiState.downloading: return 'جار تنزيل التحديث';
      case UpdateUiState.updated: return 'تم التحديث';
      case UpdateUiState.upToDate: return 'أنت في آخر إصدار';
      case UpdateUiState.error:
      case UpdateUiState.idle: return 'تحديث';
    }
  }

  Color get buttonColor {
    switch (_state) {
      case UpdateUiState.checking:
      case UpdateUiState.downloading: return AppColors.info;
      case UpdateUiState.patchAvailable:
      case UpdateUiState.apkAvailable: return AppColors.warning;
      case UpdateUiState.updated: return AppColors.success;
      case UpdateUiState.upToDate: return AppColors.neutral;
      case UpdateUiState.error: return AppColors.error;
      case UpdateUiState.idle: return AppColors.primary;
    }
  }

  Future<void> checkForUpdates() async {
    _setState(UpdateUiState.checking);
    _errorMessage = null;
    _apkManifest = null;
    try {
      final shorebirdStatus = await _shorebirdService.checkForUpdate();
      final apk = await _githubService.fetchLatestApk();

      if (apk != null && _compareVersions(apk.version, version) > 0) {
        _apkManifest = apk;
        _setState(UpdateUiState.apkAvailable);
      } else if (shorebirdStatus == UpdateStatus.outdated) {
        _setState(UpdateUiState.patchAvailable);
      } else if (shorebirdStatus == UpdateStatus.restartRequired) {
        _setState(UpdateUiState.updated);
      } else {
        _setState(UpdateUiState.upToDate);
      }
    } catch (error) {
      _errorMessage = error.toString();
      _setState(UpdateUiState.error);
    }
  }

  Future<void> applyPatch() async {
    _setState(UpdateUiState.downloading);
    try {
      await _shorebirdService.downloadUpdate();
      // تنزيل Shorebird يجهز النسخة لتعمل عند إعادة تشغيل التطبيق.
      _setState(UpdateUiState.updated);
    } catch (error) {
      _errorMessage = error.toString();
      _setState(UpdateUiState.error);
    }
  }

  Future<void> installApk() async {
    final manifest = _apkManifest;
    if (manifest == null) return;
    _setState(UpdateUiState.downloading);
    try {
      await _githubService.downloadAndOpenApk(
        manifest,
        onProgress: (_, __) {},
      );
      // تم فتح مثبت Android؛ إكمال التثبيت يتم من واجهة النظام.
      _setState(UpdateUiState.updated);
    } catch (error) {
      _errorMessage = error.toString();
      _setState(UpdateUiState.error);
    }
  }

  int _compareVersions(String first, String second) {
    List<int> parse(String value) =>
        value.split('.').map((part) => int.tryParse(part) ?? 0).toList();
    final left = parse(first);
    final right = parse(second);
    for (var i = 0; i < 4; i++) {
      final a = i < left.length ? left[i] : 0;
      final b = i < right.length ? right[i] : 0;
      if (a != b) return a.compareTo(b);
    }
    return 0;
  }

  void _setState(UpdateUiState state) {
    _state = state;
    notifyListeners();
  }

  @override
  void dispose() {
    _githubService.dispose();
    super.dispose();
  }
}
