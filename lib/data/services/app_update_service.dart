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
}

class AppUpdateService {
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/packfear/quran-ai/releases/latest';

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
      return '1.0.1+2';
    }
  }

  /// Parses tags like "v1.0.2+3", "1.0.2", "v1.2.0" into (major, minor, patch, build).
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

  static AppUpdateInfo? parseReleaseJson(
    Map<String, dynamic> json, {
    required String currentVersionRaw,
  }) {
    final tagName = (json['tag_name'] as String?)?.trim() ?? '';
    if (tagName.isEmpty) return null;

    if (!isNewerVersion(latestRaw: tagName, currentRaw: currentVersionRaw)) {
      return null;
    }

    final assets = (json['assets'] as List<dynamic>?) ?? const [];
    Map<String, dynamic>? apkAsset;
    for (final item in assets) {
      final map = item as Map<String, dynamic>;
      final name = (map['name'] as String?)?.toLowerCase() ?? '';
      if (name.endsWith('.apk')) {
        apkAsset = map;
        break;
      }
    }
    if (apkAsset == null) return null;

    final downloadUrl = apkAsset['browser_download_url'] as String? ?? '';
    if (downloadUrl.isEmpty) return null;

    final parsed = parseVersion(tagName);
    return AppUpdateInfo(
      tagName: tagName,
      latestVersion: '${parsed.major}.${parsed.minor}.${parsed.patch}',
      latestBuildNumber: parsed.build,
      downloadUrl: downloadUrl,
      releaseNotes: ((json['body'] as String?) ?? '').trim(),
      assetSizeBytes: (apkAsset['size'] as num?)?.toInt() ?? 0,
    );
  }

  static AppUpdateInfo? parseRedirectReleaseTag(
    String tagName, {
    required String currentVersionRaw,
  }) {
    final cleanedTag = tagName.trim();
    if (cleanedTag.isEmpty) return null;
    if (!isNewerVersion(latestRaw: cleanedTag, currentRaw: currentVersionRaw)) {
      return null;
    }
    final parsed = parseVersion(cleanedTag);
    final encodedTag = Uri.encodeComponent(cleanedTag);
    return AppUpdateInfo(
      tagName: cleanedTag,
      latestVersion: '${parsed.major}.${parsed.minor}.${parsed.patch}',
      latestBuildNumber: parsed.build,
      downloadUrl:
          'https://github.com/packfear/quran-ai/releases/download/$encodedTag/quran-ai-release.apk',
      releaseNotes: '',
      assetSizeBytes: 0,
    );
  }

  Future<AppUpdateInfo?> _checkViaRedirectFallback(
      String currentVersion) async {
    final request = http.Request(
      'GET',
      Uri.parse('https://github.com/packfear/quran-ai/releases/latest'),
    )..followRedirects = false;
    final streamed =
        await _client.send(request).timeout(const Duration(seconds: 12));
    final location = streamed.headers['location'] ?? '';
    await streamed.stream.drain<void>();

    final match = RegExp(r'/releases/tag/([^/?#]+)').firstMatch(location);
    if (match == null) return null;
    final tag = Uri.decodeComponent(match.group(1)!);
    return parseRedirectReleaseTag(tag, currentVersionRaw: currentVersion);
  }

  Future<AppUpdateInfo?> checkForUpdate({String? overrideCurrentVersion}) async {
    final currentVersion =
        overrideCurrentVersion ?? await getCurrentVersionLabel();
    final response = await _client.get(
      Uri.parse(latestReleaseApiUrl),
      headers: const {'Accept': 'application/vnd.github+json'},
    ).timeout(const Duration(seconds: 12));

    if (response.statusCode == 404) {
      return null;
    }
    if (response.statusCode == 403 || response.statusCode == 429) {
      return _checkViaRedirectFallback(currentVersion);
    }
    if (response.statusCode != 200) {
      throw Exception('فشل التحقق من التحديثات (${response.statusCode})');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    return parseReleaseJson(decoded, currentVersionRaw: currentVersion);
  }

  Future<void> downloadAndInstallUpdate(
    AppUpdateInfo info, {
    void Function(double progress)? onProgress,
  }) async {
    final dir = await getTemporaryDirectory();
    final apkFile = File('${dir.path}/quran_ai_update.apk');
    if (await apkFile.exists()) {
      await apkFile.delete();
    }

    final request = http.Request('GET', Uri.parse(info.downloadUrl));
    final streamed = await _client.send(request).timeout(
          const Duration(seconds: 30),
        );

    if (streamed.statusCode != 200) {
      throw Exception('فشل تحميل التحديث (${streamed.statusCode})');
    }

    final totalBytes = streamed.contentLength ?? info.assetSizeBytes;
    var received = 0;
    final sink = apkFile.openWrite();

    try {
      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0 && onProgress != null) {
          onProgress((received / totalBytes).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    final result = await OpenFilex.open(
      apkFile.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type == ResultType.permissionDenied) {
      throw Exception(
        'يرجى تفعيل صلاحية "السماح بتثبيت التطبيقات من هذا المصدر" لـ Quran AI في إعدادات أندرويد ثم إعادة المحاولة.',
      );
    }
    if (result.type != ResultType.done) {
      throw Exception('تعذّر فتح مثبّت التحديث: ${result.message}');
    }
  }
}
