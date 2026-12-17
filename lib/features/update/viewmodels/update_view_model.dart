import 'package:flutter/material.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

import '../../../core/constants/app_version.dart';
import '../../../core/theme/app_colors.dart';
import '../models/update_manifest.dart';
import '../services/github_update_service.dart';
import '../services/shorebird_update_service.dart';

enum UpdateUiState {
  idle,
  checking,
  patchAvailable,
  apkAvailable,
  downloading,
  apkDownloaded,
  updated,
  upToDate,
  error,
}

/// يدير فحص التحديثات والتنزيل واستعادة حالة APK بين مرات تشغيل التطبيق.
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
  double _downloadProgress = 0;
  bool _downloadingApk = false;

  UpdateUiState get state => _state;
  UpdateManifest? get apkManifest => _apkManifest;
  String? get errorMessage => _errorMessage;
  String get version => AppVersion.current;
  int get downloadPercent =>
      (_downloadProgress * 100).round().clamp(0, 100).toInt();
  bool get isBusy =>
      _state == UpdateUiState.checking || _state == UpdateUiState.downloading;

  String get buttonLabel {
    switch (_state) {
      case UpdateUiState.checking:
        return 'جار البحث عن تحديث';
      case UpdateUiState.patchAvailable:
        return 'تطبيق التحديث';
      case UpdateUiState.apkAvailable:
        return 'تنزيل التحديث';
      case UpdateUiState.downloading:
        return _downloadingApk
            ? 'تنزيل التحديث $downloadPercent%'
            : 'جار تنزيل تحديث التطبيق';
      case UpdateUiState.apkDownloaded:
        return 'تثبيت التحديث';
      case UpdateUiState.updated:
        return 'تم التحديث';
      case UpdateUiState.upToDate:
        return 'أنت في آخر إصدار';
      case UpdateUiState.error:
        return _apkManifest == null
            ? 'إعادة البحث عن تحديث'
            : 'استكمال تنزيل التحديث';
      case UpdateUiState.idle:
        return 'البحث عن تحديث';
    }
  }

  Color get buttonColor {
    switch (_state) {
      case UpdateUiState.checking:
      case UpdateUiState.downloading:
        return AppColors.info;
      case UpdateUiState.patchAvailable:
      case UpdateUiState.apkAvailable:
        return AppColors.warning;
      case UpdateUiState.apkDownloaded:
      case UpdateUiState.updated:
        return AppColors.success;
      case UpdateUiState.upToDate:
        return AppColors.neutral;
      case UpdateUiState.error:
        return AppColors.error;
      case UpdateUiState.idle:
        return AppColors.primary;
    }
  }

  Future<void> checkForUpdates() async {
    _setState(UpdateUiState.checking);
    _errorMessage = null;
    _downloadProgress = 0;
    _downloadingApk = false;
    UpdateManifest? cachedManifest;

    try {
      cachedManifest = await _githubService.loadSavedManifest();
      final shorebirdStatus = await _shorebirdService.checkForUpdate();
      final remoteManifest = await _githubService.fetchLatestApk();

      final candidate = remoteManifest != null &&
              _compareVersions(remoteManifest.version, version) > 0
          ? remoteManifest
          : (cachedManifest != null &&
                  _compareVersions(cachedManifest.version, version) > 0
              ? cachedManifest
              : null);

      if (candidate != null) {
        _apkManifest = candidate;
        final downloaded = await _githubService.hasDownloadedApk(candidate);
        _setState(downloaded
            ? UpdateUiState.apkDownloaded
            : UpdateUiState.apkAvailable);
        return;
      }

      if (cachedManifest != null &&
          _compareVersions(cachedManifest.version, version) <= 0) {
        await _githubService.clearSavedApk(cachedManifest);
      }

      _apkManifest = null;
      if (shorebirdStatus == UpdateStatus.outdated) {
        _setState(UpdateUiState.patchAvailable);
      } else if (shorebirdStatus == UpdateStatus.restartRequired) {
        _setState(UpdateUiState.updated);
      } else {
        _setState(UpdateUiState.upToDate);
      }
    } catch (error) {
      if (cachedManifest != null &&
          _compareVersions(cachedManifest.version, version) > 0) {
        _apkManifest = cachedManifest;
        final downloaded = await _githubService.hasDownloadedApk(cachedManifest);
        final partialLength =
            await _githubService.partialDownloadLength(cachedManifest);
        if (downloaded) {
          _setState(UpdateUiState.apkDownloaded);
        } else {
          if (cachedManifest.fileSize > 0) {
            _downloadProgress =
                (partialLength / cachedManifest.fileSize).clamp(0.0, 1.0).toDouble();
          }
          _setState(UpdateUiState.apkAvailable);
        }
      } else {
        _errorMessage = error.toString();
        _setState(UpdateUiState.error);
      }
    }
  }

  Future<void> applyPatch() async {
    _downloadingApk = false;
    _setState(UpdateUiState.downloading);
    try {
      await _shorebirdService.downloadUpdateAndRestart();
      _setState(UpdateUiState.updated);
    } catch (error) {
      _errorMessage = error.toString();
      _setState(UpdateUiState.error);
    }
  }

  /// ينزّل APK أو يستكمل الجزء المتبقي، ثم ينتظر ضغط المستخدم لتثبيته.
  Future<void> installApk() async {
    final manifest = _apkManifest;
    if (manifest == null) return;

    if (_state == UpdateUiState.apkDownloaded ||
        await _githubService.hasDownloadedApk(manifest)) {
      try {
        await _githubService.openDownloadedApk(manifest);
        // يبقى زر التثبيت متاحاً إذا أغلق المستخدم مثبت Android دون إكمال التثبيت.
        notifyListeners();
      } catch (error) {
        _errorMessage = error.toString();
        _setState(UpdateUiState.error);
      }
      return;
    }

    _downloadProgress = 0;
    _downloadingApk = true;
    _setState(UpdateUiState.downloading);
    try {
      await _githubService.downloadApk(
        manifest,
        onProgress: (received, total) {
          final effectiveTotal = total > 0 ? total : manifest.fileSize;
          if (effectiveTotal > 0) {
            _downloadProgress =
                (received / effectiveTotal).clamp(0.0, 1.0).toDouble();
          }
          notifyListeners();
        },
      );
      _downloadProgress = 1;
      _downloadingApk = false;
      _setState(UpdateUiState.apkDownloaded);
    } catch (error) {
      _downloadingApk = false;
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
