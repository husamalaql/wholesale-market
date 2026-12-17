import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../models/update_manifest.dart';

/// يدير تنزيل APK في مساحة دائمة مع استكمال الملفات الجزئية وفتح مثبت Android.
class GitHubUpdateService {
  GitHubUpdateService({http.Client? client, Dio? dio})
      : _client = client ?? http.Client(),
        _dio = dio ?? Dio();

  static final Uri _latestReleaseUri = Uri.parse(
    'https://api.github.com/repos/husamalaql/wholesale-market/releases/latest',
  );

  final http.Client _client;
  final Dio _dio;

  Future<Directory> _updatesDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory('${support.path}/updates');
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  String _safeFileName(String name) =>
      name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  Future<File> _manifestFile() async {
    final directory = await _updatesDirectory();
    return File('${directory.path}/latest-apk.json');
  }

  Future<File> _apkFile(UpdateManifest manifest) async {
    final directory = await _updatesDirectory();
    return File('${directory.path}/${_safeFileName(manifest.fileName)}');
  }

  Future<File> _partialFile(UpdateManifest manifest) async {
    final file = await _apkFile(manifest);
    return File('${file.path}.part');
  }

  Future<UpdateManifest?> fetchLatestApk() async {
    final response = await _client.get(_latestReleaseUri, headers: const {
      'Accept': 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
    });
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw HttpException('تعذر قراءة إصدار GitHub (HTTP ${response.statusCode}).');
    }

    final manifest = UpdateManifest.fromGitHubJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
    final file = await _manifestFile();
    await file.writeAsString(manifest.toJsonString(), flush: true);
    return manifest;
  }

  /// يستعيد بيانات آخر APK معروف لمتابعة تنزيله أو تثبيته دون اتصال.
  Future<UpdateManifest?> loadSavedManifest() async {
    final file = await _manifestFile();
    if (!await file.exists()) return null;
    try {
      return UpdateManifest.fromJson(
        jsonDecode(await file.readAsString()) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<bool> hasDownloadedApk(UpdateManifest manifest) async {
    final file = await _apkFile(manifest);
    if (!await file.exists()) return false;
    final length = await file.length();
    if (length == 0 || (manifest.fileSize > 0 && length != manifest.fileSize)) {
      return false;
    }
    return _hasZipSignature(file);
  }

  Future<int> partialDownloadLength(UpdateManifest manifest) async {
    final file = await _partialFile(manifest);
    return await file.exists() ? file.length() : 0;
  }

  Future<bool> _hasZipSignature(File file) async {
    RandomAccessFile? handle;
    try {
      handle = await file.open();
      final bytes = await handle.read(4);
      return bytes.length == 4 &&
          bytes[0] == 0x50 &&
          bytes[1] == 0x4b &&
          bytes[2] == 0x03 &&
          bytes[3] == 0x04;
    } catch (_) {
      return false;
    } finally {
      await handle?.close();
    }
  }

  /// يستكمل الملف الجزئي من آخر بايت محفوظ ويعرض حجم البيانات المستلمة فعلياً.
  Future<void> downloadApk(
    UpdateManifest manifest, {
    required void Function(int received, int total) onProgress,
  }) =>
      _downloadApk(manifest, onProgress: onProgress, allowFreshRetry: true);

  Future<void> _downloadApk(
    UpdateManifest manifest, {
    required void Function(int received, int total) onProgress,
    required bool allowFreshRetry,
  }) async {
    final partial = await _partialFile(manifest);
    final completed = await _apkFile(manifest);
    var existing = await partial.exists() ? await partial.length() : 0;

    if (manifest.fileSize > 0 && existing >= manifest.fileSize) {
      if (await _hasZipSignature(partial)) {
        if (await completed.exists()) await completed.delete();
        await partial.rename(completed.path);
        onProgress(manifest.fileSize, manifest.fileSize);
        return;
      }
      await partial.delete();
      existing = 0;
    }

    final headers = <String, dynamic>{};
    if (existing > 0) headers['Range'] = 'bytes=$existing-';

    late final Response<ResponseBody> response;
    try {
      response = await _dio.get<ResponseBody>(
        manifest.downloadUrl,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: true,
          receiveTimeout: const Duration(minutes: 10),
          headers: headers,
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
        ),
      );
    } on DioException catch (error) {
      if (error.response?.statusCode == 416 &&
          existing > 0 &&
          allowFreshRetry) {
        if (await partial.exists()) await partial.delete();
        return _downloadApk(
          manifest,
          onProgress: onProgress,
          allowFreshRetry: false,
        );
      }
      rethrow;
    }

    final status = response.statusCode ?? 0;
    if (status != 200 && status != 206) {
      throw HttpException('تعذر تنزيل ملف التحديث (HTTP $status).');
    }

    var append = existing > 0 && status == 206;
    if (append) {
      final contentRange = response.headers.value('content-range') ?? '';
      final match = RegExp(r'^bytes (\d+)-\d+/(\d+|\*)$')
          .firstMatch(contentRange);
      if (match == null || int.tryParse(match.group(1)!) != existing) {
        append = false;
        if (allowFreshRetry) {
          await response.data?.stream.drain();
          if (await partial.exists()) await partial.delete();
          return _downloadApk(
            manifest,
            onProgress: onProgress,
            allowFreshRetry: false,
          );
        }
        throw const HttpException('تعذر استكمال ملف التحديث من موضعه المحفوظ.');
      }
    }

    final offset = append ? existing : 0;
    final contentLength = int.tryParse(
      response.headers.value('content-length') ?? '',
    );
    final contentRange = response.headers.value('content-range') ?? '';
    final rangeMatch =
        RegExp(r'^bytes \d+-\d+/(\d+)$').firstMatch(contentRange);
    final total = manifest.fileSize > 0
        ? manifest.fileSize
        : (rangeMatch == null
            ? (contentLength == null ? 0 : contentLength + offset)
            : int.tryParse(rangeMatch.group(1)!) ?? 0);

    final handle = await partial.open(
      mode: append ? FileMode.append : FileMode.write,
    );
    var received = offset;
    onProgress(received, total);
    try {
      final stream = response.data?.stream;
      if (stream == null) {
        throw const FileSystemException('استجابة التنزيل فارغة.');
      }
      await for (final chunk in stream) {
        await handle.writeFrom(chunk);
        await handle.flush();
        received += chunk.length;
        onProgress(received, total);
      }
    } finally {
      await handle.close();
    }

    final actualLength = await partial.length();
    if (actualLength == 0 ||
        (total > 0 && actualLength != total) ||
        (manifest.fileSize > 0 && actualLength != manifest.fileSize)) {
      throw const FileSystemException(
        'لم يكتمل تنزيل ملف التحديث. احتُفظ بالجزء الذي تم تنزيله لاستكماله لاحقاً.',
      );
    }
    if (!await _hasZipSignature(partial)) {
      await partial.delete();
      throw const FileSystemException('الملف الذي تم تنزيله ليس ملف APK صالحاً.');
    }

    if (await completed.exists()) await completed.delete();
    await partial.rename(completed.path);
    onProgress(actualLength, total > 0 ? total : actualLength);
  }

  /// يفتح ملف APK المحفوظ بعد اكتمال التنزيل دون إعادة تنزيله.
  Future<void> openDownloadedApk(UpdateManifest manifest) async {
    if (!await hasDownloadedApk(manifest)) {
      throw const FileSystemException('ملف التحديث المكتمل غير موجود.');
    }
    final file = await _apkFile(manifest);
    await OpenFilex.open(
      file.path,
      type: 'application/vnd.android.package-archive',
    );
  }

  /// يحذف نسخة التحديث المحلية بعد تشغيل الإصدار الذي كانت مخصصة له.
  Future<void> clearSavedApk(UpdateManifest manifest) async {
    final completed = await _apkFile(manifest);
    final partial = await _partialFile(manifest);
    final metadata = await _manifestFile();
    if (await completed.exists()) await completed.delete();
    if (await partial.exists()) await partial.delete();
    if (await metadata.exists()) await metadata.delete();
  }

  void dispose() => _client.close();
}
