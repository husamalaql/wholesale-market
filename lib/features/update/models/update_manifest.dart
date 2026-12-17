import 'dart:convert';

/// بيانات ملف APK المنشور ضمن GitHub Release.
class UpdateManifest {
  const UpdateManifest({
    required this.version,
    required this.downloadUrl,
    required this.fileName,
    required this.fileSize,
    required this.releaseNotes,
  });

  final String version;
  final String downloadUrl;
  final String fileName;
  final int fileSize;
  final String releaseNotes;

  factory UpdateManifest.fromGitHubJson(Map<String, dynamic> json) {
    final assets = (json['assets'] as List<dynamic>? ?? const []);
    Map<String, dynamic>? apk;
    for (final item in assets) {
      final asset = item as Map<String, dynamic>;
      final name = (asset['name'] as String? ?? '').toLowerCase();
      if (name.endsWith('.apk')) {
        apk = asset;
        break;
      }
    }
    if (apk == null) {
      throw const FormatException('لا يوجد ملف APK ضمن الإصدار المنشور.');
    }
    return UpdateManifest(
      version: (json['tag_name'] as String? ?? '').replaceFirst(RegExp(r'^v'), ''),
      downloadUrl: apk['browser_download_url'] as String,
      fileName: apk['name'] as String? ?? 'wholesale-market.apk',
      fileSize: apk['size'] as int? ?? 0,
      releaseNotes: json['body'] as String? ?? 'لا توجد ملاحظات لهذا الإصدار.',
    );
  }

  /// يحفظ بيانات الإصدار محلياً لاستعادة التنزيل حتى عند انقطاع الإنترنت.
  Map<String, Object?> toJson() => {
        'version': version,
        'downloadUrl': downloadUrl,
        'fileName': fileName,
        'fileSize': fileSize,
        'releaseNotes': releaseNotes,
      };

  factory UpdateManifest.fromJson(Map<String, dynamic> json) => UpdateManifest(
        version: json['version'] as String,
        downloadUrl: json['downloadUrl'] as String,
        fileName: json['fileName'] as String,
        fileSize: json['fileSize'] as int? ?? 0,
        releaseNotes: json['releaseNotes'] as String? ?? '',
      );

  String get formattedSize => fileSize <= 0
      ? 'غير معروف'
      : '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';

  String toJsonString() => jsonEncode(toJson());
}
