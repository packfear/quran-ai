import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

class AppUpdateInfo {
  final String tagName;
  final String latestVersion;
  final int latestBuildNumber;
  final String downloadUrl;
  final String releaseNotes;
  final int assetSizeBytes;

  const AppUpdateInfo({
    required this.tagName,
    required this.latestVersion,
    required this.latestBuildNumber,
    required this.downloadUrl,
    required this.releaseNotes,
    required this.assetSizeBytes,
  });

  String get displayVersion =>
      latestBuildNumber > 0 ? '$latestVersion+$latestBuildNumber' : latestVersion;

  String get formattedSize {
    if (assetSizeBytes <= 0) return '';
    final mb = assetSizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  Map<String, dynamic> toJson() => {
        'tagName': tagName,
        'latestVersion': latestVersion,
        'latestBuildNumber': latestBuildNumber,
        'downloadUrl': downloadUrl,
        'releaseNotes': releaseNotes,
        'assetSizeBytes': assetSizeBytes,
      };

  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) {
    return AppUpdateInfo(
      tagName: (json['tagName'] as String?) ?? '',
      latestVersion: (json['latestVersion'] as String?) ?? '',
      latestBuildNumber: (json['latestBuildNumber'] as num?)?.toInt() ?? 0,
      downloadUrl: (json['downloadUrl'] as String?) ?? '',
      releaseNotes: (json['releaseNotes'] as String?) ?? '',
      assetSizeBytes: (json['assetSizeBytes'] as num?)?.toInt() ?? 0,
    );
  }
}

class AppUpdateService {
  static const String githubOwner = 'packfear';
  static const String githubRepo = 'quran-ai';
  static const String githubLatestReleaseUrl =
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';

  static const String driveFolderId = '1MPIr4BP2V2eN1uSl1So8_T2RniMslHHI';
  static const String driveManifestFileId = '1NAH-nD48Xdo3h153numyF0o8iDryurWJ';
  static const String driveApkFileId = '1deodAUX85VzeEtlwEItaZyp1zhJMum82';

  static const String driveManifestUrl =
      'https://drive.google.com/uc?export=download&id=$driveManifestFileId';
  static const String defaultDriveApkUrl =
      'https://drive.usercontent.google.com/download?id=$driveApkFileId&export=download&confirm=t';

  static const Map<String, String> _githubHeaders = {
    'Accept': 'application/vnd.github+json',
    'User-Agent': 'quran-ai-android',
  };

  final http.Client _client;

  AppUpdateService({http.Client? client}) : _client = client ?? http.Client();

  Future<String> getCurrentVersionLabel() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.buildNumber.isNotEmpty) {
        return '${info.version}+${info.buildNumber}';
      }
      return info.version;
    } catch (_) {
      return '1.0.19+20';
    }
  }

  /// Parses tags like "v1.0.4+5", "1.0.4+5", "v1.2.0" into (major, minor, patch, build).
  static ({int major, int minor, int patch, int build}) parseVersion(
      String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final plusSplit = cleaned.split('+');
    final corePart = plusSplit.first;
    final build = plusSplit.length > 1 ? (int.tryParse(plusSplit[1]) ?? 0) : 0;

    final segments = corePart.split('.');
    final major = segments.isNotEmpty ? (int.tryParse(segments[0]) ?? 0) : 0;
    final minor = segments.length > 1 ? (int.tryParse(segments[1]) ?? 0) : 0;
    final patch = segments.length > 2 ? (int.tryParse(segments[2]) ?? 0) : 0;
    return (major: major, minor: minor, patch: patch, build: build);
  }

  static bool isNewerVersion({
    required String latestRaw,
    required String currentRaw,
  }) {
    final latest = parseVersion(latestRaw);
    final current = parseVersion(currentRaw);

    if (latest.major != current.major) return latest.major > current.major;
    if (latest.minor != current.minor) return latest.minor > current.minor;
    if (latest.patch != current.patch) return latest.patch > current.patch;
    return latest.build > current.build;
  }

  /// Parses GitHub Releases `/releases/latest` payload.
  static AppUpdateInfo? parseGitHubReleaseJson(
    Map<String, dynamic> json, {
    required String currentVersionRaw,
  }) {
    if (json['draft'] == true) return null;
    final tagName = (json['tag_name'] as String?)?.trim() ?? '';
    if (tagName.isEmpty) return null;

    if (!isNewerVersion(latestRaw: tagName, currentRaw: currentVersionRaw)) {
      return null;
    }

    final assetsRaw = json['assets'];
    if (assetsRaw is! List) return null;

    Map<String, dynamic>? selectedAsset;
    for (final item in assetsRaw) {
      if (item is! Map<String, dynamic>) continue;
      final name = ((item['name'] as String?) ?? '').toLowerCase();
      if (!name.endsWith('.apk')) continue;
      if (name == 'quran-ai-release.apk') {
        selectedAsset = item;
        break;
      }
      selectedAsset ??= item;
    }

    if (selectedAsset == null) return null;
    final downloadUrl =
        (selectedAsset['browser_download_url'] as String?)?.trim() ?? '';
    if (downloadUrl.isEmpty) return null;

    final parsed = parseVersion(tagName);
    return AppUpdateInfo(
      tagName: tagName,
      latestVersion: '${parsed.major}.${parsed.minor}.${parsed.patch}',
      latestBuildNumber: parsed.build,
      downloadUrl: downloadUrl,
      releaseNotes: ((json['body'] as String?) ?? '').trim(),
      assetSizeBytes: (selectedAsset['size'] as num?)?.toInt() ?? 0,
    );
  }

  /// Parses Google Drive `update.json` manifest (kept for compatibility).
  static AppUpdateInfo? parseDriveManifestJson(
    Map<String, dynamic> json, {
    required String currentVersionRaw,
  }) {
    final version = (json['version'] as String?)?.trim() ?? '';
    final buildNumber = (json['buildNumber'] as num?)?.toInt() ?? 0;
    final tagName = ((json['tagName'] as String?)?.trim() ?? '').isNotEmpty
        ? (json['tagName'] as String).trim()
        : (buildNumber > 0 ? 'v$version+$buildNumber' : 'v$version');

    if (version.isEmpty && tagName == 'v') return null;

    final latestRaw = buildNumber > 0 && !tagName.contains('+')
        ? '$tagName+$buildNumber'
        : tagName;
    if (!isNewerVersion(latestRaw: latestRaw, currentRaw: currentVersionRaw)) {
      return null;
    }

    final parsed = parseVersion(latestRaw);
    final apkUrl = ((json['apkUrl'] as String?)?.trim() ?? '').isNotEmpty
        ? (json['apkUrl'] as String).trim()
        : defaultDriveApkUrl;

    return AppUpdateInfo(
      tagName: tagName,
      latestVersion: '${parsed.major}.${parsed.minor}.${parsed.patch}',
      latestBuildNumber: parsed.build,
      downloadUrl: apkUrl,
      releaseNotes: ((json['releaseNotes'] as String?) ?? '').trim(),
      assetSizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
    );
  }

  Future<AppUpdateInfo?> checkForUpdate({String? overrideCurrentVersion}) async {
    final currentVersion =
        overrideCurrentVersion ?? await getCurrentVersionLabel();
    final response = await _client
        .get(Uri.parse(githubLatestReleaseUrl), headers: _githubHeaders)
        .timeout(const Duration(seconds: 15));

    if (response.statusCode == 404) {
      return null;
    }
    if (response.statusCode == 403) {
      throw Exception(
        'تم تجاوز حد طلبات GitHub مؤقتاً. يرجى المحاولة بعد قليل.',
      );
    }
    if (response.statusCode != 200) {
      throw Exception('فشل التحقق من التحديثات (${response.statusCode})');
    }

    final body = utf8.decode(response.bodyBytes).trim();
    if (body.isEmpty || body.startsWith('<')) {
      throw Exception('تعذّر قراءة بيانات الإصدار من GitHub');
    }

    final decoded = jsonDecode(body) as Map<String, dynamic>;
    return parseGitHubReleaseJson(decoded, currentVersionRaw: currentVersion);
  }

  String _safeFileNameForTag(String tagName) {
    final safe = tagName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return 'quran_ai_update_$safe.apk';
  }

  Future<File> _apkFileForUpdate(AppUpdateInfo info) async {
    final dir = await getTemporaryDirectory();
    return File('${dir.path}/${_safeFileNameForTag(info.tagName)}');
  }

  Future<void> _cleanupOldApks(Directory dir, String keepFileName) async {
    final keepPartName = '$keepFileName.part';
    try {
      await for (final entity in dir.list()) {
        if (entity is File) {
          final name = entity.uri.pathSegments.last;
          final isUpdateFile = name.startsWith('quran_ai_update') &&
              (name.endsWith('.apk') || name.endsWith('.apk.part'));
          if (isUpdateFile && name != keepFileName && name != keepPartName) {
            await entity.delete();
          }
        }
      }
    } catch (_) {
      // Non-fatal cleanup error.
    }
  }

  /// Returns how many bytes are already saved in the `.part` file for [info].
  Future<int> getPartialDownloadBytes(AppUpdateInfo info) async {
    final apkFile = await _apkFileForUpdate(info);
    final partFile = File('${apkFile.path}.part');
    if (!await partFile.exists()) return 0;
    final len = await partFile.length();
    if (len <= 0) return 0;
    if (info.assetSizeBytes > 0 && len > info.assetSizeBytes) return 0;
    return len;
  }

  /// Deletes both the partial `.part` file and any cached `.apk` for [info].
  Future<void> deleteDownloadedUpdateFiles(
    AppUpdateInfo info, {
    Directory? overrideTempDir,
  }) async {
    final dir = overrideTempDir ?? await getTemporaryDirectory();
    final apkFile = File('${dir.path}/${_safeFileNameForTag(info.tagName)}');
    final partFile = File('${apkFile.path}.part');
    if (await partFile.exists()) {
      await partFile.delete();
    }
    if (await apkFile.exists()) {
      await apkFile.delete();
    }
  }

  Future<File?> getCachedApkIfValid(AppUpdateInfo info) async {
    final file = await _apkFileForUpdate(info);
    if (!await file.exists()) return null;
    final len = await file.length();
    if (len <= 0) return null;
    if (info.assetSizeBytes > 0 && len != info.assetSizeBytes) return null;
    return file;
  }

  Future<void> installApkFile(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw Exception('ملف التحديث غير موجود، يرجى إعادة التحميل.');
    }
    final result = await OpenFilex.open(
      file.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type == ResultType.permissionDenied) {
      throw Exception(
        'يرجى تفعيل صلاحية "السماح بتثبيت التطبيقات من هذا المصدر" لـ Quran AI في إعدادات أندرويد ثم الضغط على "تثبيت الآن".',
      );
    }
    if (result.type != ResultType.done) {
      throw Exception('تعذّر فتح مثبّت التحديث: ${result.message}');
    }
  }

  /// Parses total size from `Content-Range: bytes start-end/total`.
  static int? parseTotalFromContentRange(String? header) {
    if (header == null || header.isEmpty) return null;
    final slashIdx = header.lastIndexOf('/');
    if (slashIdx < 0 || slashIdx + 1 >= header.length) return null;
    final totalStr = header.substring(slashIdx + 1).trim();
    if (totalStr == '*') return null;
    return int.tryParse(totalStr);
  }

  /// Downloads (or resumes via HTTP Range) the APK for [info] into local temp storage
  /// WITHOUT opening the installer. Keeps the `.part` file on network errors/cancel so
  /// the next attempt resumes from where it stopped.
  Future<String> downloadUpdateApk(
    AppUpdateInfo info, {
    void Function(double progress, int receivedBytes, int totalBytes)? onProgress,
    bool Function()? isCancelled,
    Directory? overrideTempDir,
  }) async {
    final dir = overrideTempDir ?? await getTemporaryDirectory();
    final apkFile = File('${dir.path}/${_safeFileNameForTag(info.tagName)}');
    await _cleanupOldApks(dir, apkFile.uri.pathSegments.last);

    if (await apkFile.exists()) {
      final cachedLen = await apkFile.length();
      if (cachedLen > 0 &&
          (info.assetSizeBytes <= 0 || cachedLen == info.assetSizeBytes)) {
        onProgress?.call(1.0, cachedLen, cachedLen);
        return apkFile.path;
      }
    }

    final partFile = File('${apkFile.path}.part');
    var existingBytes = 0;
    if (await partFile.exists()) {
      final len = await partFile.length();
      if (info.assetSizeBytes > 0 && len > info.assetSizeBytes) {
        await partFile.delete();
      } else if (info.assetSizeBytes > 0 && len == info.assetSizeBytes) {
        if (await apkFile.exists()) await apkFile.delete();
        await partFile.rename(apkFile.path);
        onProgress?.call(1.0, len, info.assetSizeBytes);
        return apkFile.path;
      } else {
        existingBytes = len;
      }
    }

    if (existingBytes > 0 && info.assetSizeBytes > 0 && onProgress != null) {
      onProgress(
        (existingBytes / info.assetSizeBytes).clamp(0.0, 1.0),
        existingBytes,
        info.assetSizeBytes,
      );
    }

    final request = http.Request('GET', Uri.parse(info.downloadUrl))
      ..headers['User-Agent'] = 'quran-ai-android';
    if (existingBytes > 0) {
      request.headers['Range'] = 'bytes=$existingBytes-';
    }

    final streamed = await _client.send(request).timeout(
          const Duration(seconds: 30),
        );

    if (streamed.statusCode == 416) {
      await streamed.stream.drain<void>();
      final currentLen = await partFile.exists() ? await partFile.length() : 0;
      if (info.assetSizeBytes > 0 && currentLen == info.assetSizeBytes) {
        if (await apkFile.exists()) await apkFile.delete();
        await partFile.rename(apkFile.path);
        onProgress?.call(1.0, currentLen, info.assetSizeBytes);
        return apkFile.path;
      }
      if (await partFile.exists()) {
        await partFile.delete();
      }
      throw Exception('تعذّر استكمال التحميل، يرجى إعادة المحاولة.');
    }

    final isPartial = streamed.statusCode == 206;
    if (streamed.statusCode != 200 && !isPartial) {
      await streamed.stream.drain<void>();
      throw Exception('فشل تحميل التحديث (${streamed.statusCode})');
    }

    final contentType = streamed.headers['content-type'] ?? '';
    if (contentType.contains('text/html')) {
      await streamed.stream.drain<void>();
      throw Exception(
        'تعذّر التحميل المباشر لملف التحديث من GitHub Releases.',
      );
    }

    if (!isPartial) {
      // Server ignored Range header: restart cleanly from byte 0.
      existingBytes = 0;
    }

    final rangeTotal = isPartial
        ? parseTotalFromContentRange(streamed.headers['content-range'])
        : null;
    final totalBytes = rangeTotal ??
        (isPartial && streamed.contentLength != null
            ? existingBytes + streamed.contentLength!
            : streamed.contentLength) ??
        info.assetSizeBytes;

    var received = existingBytes;
    final sink = partFile.openWrite(
      mode: isPartial ? FileMode.append : FileMode.write,
    );

    try {
      await for (final chunk in streamed.stream.timeout(
        const Duration(seconds: 45),
      )) {
        if (isCancelled != null && isCancelled()) {
          await sink.flush();
          await sink.close();
          throw Exception('تم إيقاف التحميل مؤقتاً.');
        }
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0 && onProgress != null) {
          onProgress(
            (received / totalBytes).clamp(0.0, 1.0),
            received,
            totalBytes,
          );
        }
      }
      await sink.flush();
    } catch (_) {
      // Preserve `.part` file so the next attempt can resume via HTTP Range!
      await sink.flush();
      await sink.close();
      rethrow;
    }
    await sink.close();

    if (info.assetSizeBytes > 0 && received != info.assetSizeBytes) {
      // Preserve `.part` if smaller so it can be resumed; delete only if oversized/corrupt.
      if (received > info.assetSizeBytes && await partFile.exists()) {
        await partFile.delete();
      }
      throw Exception('التحميل غير مكتمل، اضغط استكمال التحميل للمتابعة.');
    }

    if (await apkFile.exists()) {
      await apkFile.delete();
    }
    await partFile.rename(apkFile.path);
    onProgress?.call(1.0, received, totalBytes > 0 ? totalBytes : received);
    return apkFile.path;
  }

  /// Downloads (or resumes) the update APK and opens the Android package installer.
  Future<String> downloadAndInstallUpdate(
    AppUpdateInfo info, {
    void Function(double progress)? onProgress,
  }) async {
    final path = await downloadUpdateApk(
      info,
      onProgress: onProgress == null
          ? null
          : (progress, _, _) => onProgress(progress),
    );
    await installApkFile(path);
    return path;
  }
}
