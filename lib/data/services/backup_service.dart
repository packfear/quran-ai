import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class BackupPreview {
  final int schemaVersion;
  final DateTime? exportedAt;
  final int bookmarksCount;
  final int smartGoalsCount;
  final int mistakesCount;
  final int activeDaysCount;
  final Map<String, dynamic> data;

  const BackupPreview({
    required this.schemaVersion,
    required this.exportedAt,
    required this.bookmarksCount,
    required this.smartGoalsCount,
    required this.mistakesCount,
    required this.activeDaysCount,
    required this.data,
  });
}

class BackupService {
  static const int currentSchemaVersion = 1;
  static const String appSignature = 'quran_ai_backup';

  /// Wraps user data map in a versioned JSON backup envelope.
  /// Excludes sensitive secrets like API keys by default.
  static String encodeBackup(Map<String, dynamic> data) {
    final sanitized = Map<String, dynamic>.from(data)..remove('groqApiKey');
    final envelope = {
      'app': appSignature,
      'schemaVersion': currentSchemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'data': sanitized,
    };
    return const JsonEncoder.withIndent('  ').convert(envelope);
  }

  /// Validates a JSON backup string and returns a summary preview.
  /// Throws [FormatException] if the file is invalid or corrupted.
  static BackupPreview parseAndValidate(String rawJson) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(rawJson);
    } catch (_) {
      throw const FormatException('الملف ليس بتنسيق JSON صالح.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('بنية النسخة الاحتياطية غير صالحة.');
    }
    if (decoded['app'] != appSignature) {
      throw const FormatException('هذا الملف ليس نسخة احتياطية من تطبيق Quran AI.');
    }
    final schemaVersion = (decoded['schemaVersion'] as num?)?.toInt() ?? 0;
    if (schemaVersion < 1 || schemaVersion > currentSchemaVersion) {
      throw FormatException(
        'إصدار النسخة الاحتياطية ($schemaVersion) غير مدعوم حالياً.',
      );
    }
    final data = decoded['data'];
    if (data is! Map<String, dynamic>) {
      throw const FormatException('بيانات النسخة الاحتياطية مفقودة أو تالفة.');
    }

    final exportedAtRaw = decoded['exportedAt'] as String?;
    final exportedAt =
        exportedAtRaw != null ? DateTime.tryParse(exportedAtRaw) : null;

    final bookmarks = data['bookmarks'];
    final smartGoals = data['smartGoals'];
    final mistakes = data['mistakes'];
    final activity = data['dailyActivityMinutes'];

    return BackupPreview(
      schemaVersion: schemaVersion,
      exportedAt: exportedAt,
      bookmarksCount: bookmarks is List ? bookmarks.length : 0,
      smartGoalsCount: smartGoals is List ? smartGoals.length : 0,
      mistakesCount: mistakes is List ? mistakes.length : 0,
      activeDaysCount: activity is Map
          ? activity.values.where((v) => v is num && v > 0).length
          : 0,
      data: data,
    );
  }

  /// Writes [jsonContent] to a temp file and opens the system share sheet.
  static Future<File> shareBackupJson(String jsonContent) async {
    final dir = await getTemporaryDirectory();
    final now = DateTime.now();
    final date =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final file = File('${dir.path}/quran-ai-backup-$date.json');
    await file.writeAsString(jsonContent, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: 'نسخة احتياطية • Quran AI ($date)',
      ),
    );
    return file;
  }

  /// Opens a system file picker for selecting a `.json` backup file.
  /// Returns null if the user cancelled.
  static Future<String?> pickBackupJson() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final picked = result.files.first;
    if (picked.bytes != null) {
      return utf8.decode(picked.bytes!);
    }
    if (picked.path != null) {
      return File(picked.path!).readAsString();
    }
    return null;
  }
}
