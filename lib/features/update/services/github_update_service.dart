import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../models/update_manifest.dart';

/// جلب آخر APK من GitHub وتنزيله ثم فتح مثبت Android.
class GitHubUpdateService {
  GitHubUpdateService({http.Client? client, Dio? dio})
      : _client = client ?? http.Client(),
        _dio = dio ?? Dio();

  static final Uri _latestReleaseUri = Uri.parse(
    'https://api.github.com/repos/husamalaql/wholesale-market/releases/latest',
  );

  final http.Client _client;
  final Dio _dio;

  Future<UpdateManifest?> fetchLatestApk() async {
    final response = await _client.get(_latestReleaseUri, headers: const {
      'Accept': 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
    });
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw HttpException('تعذر قراءة إصدار GitHub (HTTP ${response.statusCode}).');
    }
    return UpdateManifest.fromGitHubJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<void> downloadAndOpenApk(
    UpdateManifest manifest, {
    required void Function(int received, int total) onProgress,
  }) async {
    final directory = await getTemporaryDirectory();
    final path = '${directory.path}/${manifest.fileName}';
    await _dio.download(
      manifest.downloadUrl,
      path,
      onReceiveProgress: onProgress,
      options: Options(
        followRedirects: true,
        receiveTimeout: const Duration(minutes: 5),
      ),
    );
    final file = File(path);
    if (!await file.exists() || await file.length() == 0) {
      throw const FileSystemException('ملف APK الذي تم تنزيله غير صالح.');
    }
    await OpenFilex.open(
      path,
      type: 'application/vnd.android.package-archive',
    );
  }

  void dispose() => _client.close();
}
