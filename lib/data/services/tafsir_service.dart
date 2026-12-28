import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

enum TafsirSourceType {
  alquranCloud,
  spa5kCdn,
}

class TafsirEdition {
  final String id;
  final String nameAr;
  final String authorAr;
  final String descriptionAr;
  final String approxSizeLabel;
  final TafsirSourceType sourceType;
  final String sourceKey;

  const TafsirEdition({
    required this.id,
    required this.nameAr,
    required this.authorAr,
    required this.descriptionAr,
    required this.approxSizeLabel,
    required this.sourceType,
    required this.sourceKey,
  });
}

class TafsirService {
  static const List<TafsirEdition> catalog = [
    TafsirEdition(
      id: 'ar.muyassar',
      nameAr: 'التفسير الميسر',
      authorAr: 'مجمع الملك فهد',
      descriptionAr: 'تفسير موجز وميسّر لمعاني الآيات بأسلوب واضح.',
      approxSizeLabel: '3.1 MB',
      sourceType: TafsirSourceType.alquranCloud,
      sourceKey: 'ar.muyassar',
    ),
    TafsirEdition(
      id: 'ar.jalalayn',
      nameAr: 'تفسير الجلالين',
      authorAr: 'المحلي والسيوطي',
      descriptionAr: 'تفسير مختصر مشهور يركز على المعنى المباشر.',
      approxSizeLabel: '2.5 MB',
      sourceType: TafsirSourceType.alquranCloud,
      sourceKey: 'ar.jalalayn',
    ),
    TafsirEdition(
      id: 'ar-tafsir-as-saadi',
      nameAr: 'تفسير السعدي',
      authorAr: 'الشيخ عبد الرحمن السعدي',
      descriptionAr: 'تيسير الكريم الرحمن في تفسير كلام المنان.',
      approxSizeLabel: '4.5 MB',
      sourceType: TafsirSourceType.spa5kCdn,
      sourceKey: 'ar-tafsir-as-saadi',
    ),
    TafsirEdition(
      id: 'ar-tafsir-ibn-kathir',
      nameAr: 'تفسير ابن كثير',
      authorAr: 'الإمام الحافظ ابن كثير',
      descriptionAr: 'تفسير القرآن العظيم بالمأثور والآثار.',
      approxSizeLabel: '18 MB',
      sourceType: TafsirSourceType.spa5kCdn,
      sourceKey: 'ar-tafsir-ibn-kathir',
    ),
    TafsirEdition(
      id: 'ar.waseet',
      nameAr: 'التفسير الوسيط',
      authorAr: 'د. محمد سيد طنطاوي',
      descriptionAr: 'تفسير معاصر يجمع بين البيان اللغوي والمعنى.',
      approxSizeLabel: '7.0 MB',
      sourceType: TafsirSourceType.alquranCloud,
      sourceKey: 'ar.waseet',
    ),
    TafsirEdition(
      id: 'ar.baghawi',
      nameAr: 'تفسير البغوي',
      authorAr: 'الإمام البغوي',
      descriptionAr: 'معالم التنزيل في التفسير بالمأثور.',
      approxSizeLabel: '9.0 MB',
      sourceType: TafsirSourceType.alquranCloud,
      sourceKey: 'ar.baghawi',
    ),
    TafsirEdition(
      id: 'ar.qurtubi',
      nameAr: 'تفسير القرطبي',
      authorAr: 'الإمام القرطبي',
      descriptionAr: 'الجامع لأحكام القرآن.',
      approxSizeLabel: '22 MB',
      sourceType: TafsirSourceType.alquranCloud,
      sourceKey: 'ar.qurtubi',
    ),
  ];

  static TafsirEdition? findEdition(String id) {
    for (final edition in catalog) {
      if (edition.id == id) return edition;
    }
    return null;
  }

  final Directory? _customBaseDir;
  final Map<String, Map<String, String>> _memoryCache = {};

  TafsirService({Directory? baseDir}) : _customBaseDir = baseDir;

  Future<Directory> _tafsirsDir() async {
    final base = _customBaseDir ?? await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/tafsirs');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _fileFor(String tafsirId) async {
    final dir = await _tafsirsDir();
    return File('${dir.path}/$tafsirId.json');
  }

  Future<Set<String>> listDownloadedIds() async {
    final dir = await _tafsirsDir();
    if (!await dir.exists()) return {};
    final ids = <String>{};
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.endsWith('.json')) {
        final name = entity.uri.pathSegments.last;
        final id = name.substring(0, name.length - 5);
        if (await entity.length() > 10) {
          ids.add(id);
        }
      }
    }
    return ids;
  }

  Future<bool> isDownloaded(String tafsirId) async {
    if (_memoryCache.containsKey(tafsirId)) return true;
    final file = await _fileFor(tafsirId);
    return await file.exists() && await file.length() > 10;
  }

  Future<String?> getAyahTafsir(
    String tafsirId,
    int surahId,
    int ayahNumber,
  ) async {
    var map = _memoryCache[tafsirId];
    if (map == null) {
      final file = await _fileFor(tafsirId);
      if (!await file.exists()) return null;
      try {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          map = decoded.map((k, v) => MapEntry(k, v.toString()));
          _memoryCache[tafsirId] = map;
        }
      } catch (_) {
        return null;
      }
    }
    return map?['$surahId:$ayahNumber'];
  }

  Future<void> saveTafsirMap(
    String tafsirId,
    Map<String, String> entries,
  ) async {
    final file = await _fileFor(tafsirId);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(entries), flush: true);
    if (await file.exists()) {
      await file.delete();
    }
    await tmp.rename(file.path);
    _memoryCache[tafsirId] = entries;
  }

  Future<void> deleteTafsir(String tafsirId) async {
    _memoryCache.remove(tafsirId);
    final file = await _fileFor(tafsirId);
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<void> downloadTafsir(
    TafsirEdition edition, {
    required void Function(double progress) onProgress,
  }) async {
    onProgress(0.02);
    final Map<String, String> entries;
    switch (edition.sourceType) {
      case TafsirSourceType.alquranCloud:
        entries = await _downloadFromAlquranCloud(edition.sourceKey, onProgress);
        break;
      case TafsirSourceType.spa5kCdn:
        entries = await _downloadFromSpa5kCdn(edition.sourceKey, onProgress);
        break;
    }

    if (entries.isEmpty) {
      throw Exception('لم يتم العثور على نصوص التفسير في المصدر.');
    }

    await saveTafsirMap(edition.id, entries);
    onProgress(1.0);
  }

  Future<Map<String, String>> _downloadFromAlquranCloud(
    String identifier,
    void Function(double progress) onProgress,
  ) async {
    final client = http.Client();
    try {
      final uri = Uri.parse('https://api.alquran.cloud/v1/quran/$identifier');
      final request = http.Request('GET', uri);
      final response = await client.send(request).timeout(
            const Duration(seconds: 60),
          );
      if (response.statusCode != 200) {
        throw Exception('فشل تحميل التفسير (HTTP ${response.statusCode})');
      }

      final total = response.contentLength ?? 0;
      final bytes = <int>[];
      var received = 0;
      await for (final chunk in response.stream) {
        bytes.addAll(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress((received / total).clamp(0.02, 0.90));
        }
      }

      onProgress(0.94);
      final rawJson = utf8.decode(bytes);
      return parseAlquranCloudPayload(rawJson);
    } finally {
      client.close();
    }
  }

  Future<Map<String, String>> _downloadFromSpa5kCdn(
    String slug,
    void Function(double progress) onProgress,
  ) async {
    final client = http.Client();
    final combined = <String, String>{};
    const totalSurahs = 114;
    const batchSize = 8;
    var completed = 0;

    try {
      for (var start = 1; start <= totalSurahs; start += batchSize) {
        final end = (start + batchSize - 1).clamp(1, totalSurahs);
        final futures = <Future<void>>[];
        for (var surahId = start; surahId <= end; surahId++) {
          futures.add(() async {
            final uri = Uri.parse(
              'https://cdn.jsdelivr.net/gh/spa5k/tafsir_api@main/tafsir/$slug/$surahId.json',
            );
            final res = await client.get(uri).timeout(
                  const Duration(seconds: 30),
                );
            if (res.statusCode != 200) {
              throw Exception(
                'فشل تحميل السورة $surahId (HTTP ${res.statusCode})',
              );
            }
            final parsed = parseSpa5kSurahPayload(
              utf8.decode(res.bodyBytes),
              fallbackSurahId: surahId,
            );
            combined.addAll(parsed);
            completed++;
            onProgress((completed / totalSurahs).clamp(0.02, 0.96));
          }());
        }
        await Future.wait(futures);
      }
      return combined;
    } finally {
      client.close();
    }
  }

  static Map<String, String> parseAlquranCloudPayload(String rawJson) {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final data = decoded['data'] as Map<String, dynamic>?;
    final surahs = data?['surahs'] as List<dynamic>? ?? const [];
    final result = <String, String>{};

    for (final s in surahs) {
      if (s is! Map<String, dynamic>) continue;
      final surahNumber = s['number'] as int?;
      if (surahNumber == null) continue;
      final ayahs = s['ayahs'] as List<dynamic>? ?? const [];
      for (final a in ayahs) {
        if (a is! Map<String, dynamic>) continue;
        final ayahNum = a['numberInSurah'] as int?;
        final text = a['text'] as String?;
        if (ayahNum != null && text != null && text.trim().isNotEmpty) {
          result['$surahNumber:$ayahNum'] = stripHtml(text);
        }
      }
    }
    return result;
  }

  static Map<String, String> parseSpa5kSurahPayload(
    String rawJson, {
    int? fallbackSurahId,
  }) {
    final decoded = jsonDecode(rawJson);
    final List<dynamic> list;
    if (decoded is List<dynamic>) {
      list = decoded;
    } else if (decoded is Map<String, dynamic>) {
      list = decoded['ayahs'] as List<dynamic>? ?? const [];
    } else {
      return const {};
    }

    final result = <String, String>{};
    for (final item in list) {
      if (item is! Map<String, dynamic>) continue;
      final surahNum = (item['surah'] as int?) ?? fallbackSurahId;
      final ayahNum = item['ayah'] as int?;
      final text = item['text'] as String?;
      if (surahNum != null &&
          ayahNum != null &&
          text != null &&
          text.trim().isNotEmpty) {
        result['$surahNum:$ayahNum'] = stripHtml(text);
      }
    }
    return result;
  }

  static String stripHtml(String input) {
    return input
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }
}
