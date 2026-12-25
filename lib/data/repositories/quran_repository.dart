import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:quran_ai/core/utils/arabic_normalizer.dart';
import 'package:quran_ai/data/models/quran_models.dart';

class AyahSearchResult {
  final Surah surah;
  final Ayah ayah;

  const AyahSearchResult({required this.surah, required this.ayah});
}

class QuranRepository {
  List<Surah> _surahs = [];
  List<Reciter> _reciters = [];
  bool _loaded = false;

  bool get isLoaded => _loaded;
  List<Surah> get surahs => _surahs;
  List<Reciter> get reciters => _reciters;

  Future<void> loadAll() async {
    if (_loaded) return;

    final quranRaw = await rootBundle.loadString('assets/data/quran_uthmani.json');
    final quranJson = jsonDecode(quranRaw) as Map<String, dynamic>;
    _surahs = (quranJson['surahs'] as List<dynamic>)
        .map((e) => Surah.fromJson(e as Map<String, dynamic>))
        .toList();

    final recitersRaw = await rootBundle.loadString('assets/data/reciters.json');
    final recitersJson = jsonDecode(recitersRaw) as Map<String, dynamic>;
    _reciters = (recitersJson['reciters'] as List<dynamic>)
        .map((e) => Reciter.fromJson(e as Map<String, dynamic>))
        .toList();

    _loaded = true;
  }

  /// Allows injecting in-memory data for unit/widget tests.
  void loadFromMemory({
    required List<Surah> surahs,
    required List<Reciter> reciters,
  }) {
    _surahs = surahs;
    _reciters = reciters;
    _loaded = true;
  }

  Surah? getSurah(int id) {
    for (final s in _surahs) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Returns all ayahs belonging to a specific Madinah Mushaf page (1..604).
  List<AyahSearchResult> getAyahsForPage(int page) {
    final results = <AyahSearchResult>[];
    for (final surah in _surahs) {
      for (final ayah in surah.ayahs) {
        if (ayah.page == page) {
          results.add(AyahSearchResult(surah: surah, ayah: ayah));
        }
      }
    }
    return results;
  }

  List<Surah> searchSurahs(String query) {
    final q = ArabicNormalizer.normalize(query);
    if (q.isEmpty) return _surahs;
    final lower = query.trim().toLowerCase();

    return _surahs.where((s) {
      final normName = ArabicNormalizer.normalize(s.name);
      return normName.contains(q) ||
          s.englishName.toLowerCase().contains(lower) ||
          s.id.toString() == lower;
    }).toList();
  }

  List<AyahSearchResult> searchAyahs(String query, {int limit = 40}) {
    final q = ArabicNormalizer.normalize(query);
    if (q.length < 2) return const [];
    final results = <AyahSearchResult>[];

    for (final surah in _surahs) {
      for (final ayah in surah.ayahs) {
        if (ArabicNormalizer.normalize(ayah.text).contains(q)) {
          results.add(AyahSearchResult(surah: surah, ayah: ayah));
          if (results.length >= limit) return results;
        }
      }
    }
    return results;
  }

  /// Returns the first Surah & Ayah for each Juz (1..30).
  List<AyahSearchResult> getJuzStarts() {
    final seen = <int>{};
    final list = <AyahSearchResult>[];
    for (final surah in _surahs) {
      for (final ayah in surah.ayahs) {
        if (!seen.contains(ayah.juz)) {
          seen.add(ayah.juz);
          list.add(AyahSearchResult(surah: surah, ayah: ayah));
        }
      }
    }
    list.sort((a, b) => a.ayah.juz.compareTo(b.ayah.juz));
    return list;
  }
}
