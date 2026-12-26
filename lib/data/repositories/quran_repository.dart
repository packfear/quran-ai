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
  final Map<int, List<AyahSearchResult>> _pageCache = {};
  Map<String, String> _warshVerses = {};
  bool _loaded = false;
  bool _warshLoaded = false;

  bool get isLoaded => _loaded;
  bool get isWarshLoaded => _warshLoaded;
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

    _buildPageCache();
    _loaded = true;
  }

  Future<void> loadWarsh() async {
    if (_warshLoaded) return;
    final raw = await rootBundle.loadString('assets/data/quran_warsh.json');
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    _warshVerses = decoded.map((k, v) => MapEntry(k, v as String));
    _warshLoaded = true;
  }

  /// Allows injecting in-memory data for unit/widget tests.
  void loadFromMemory({
    required List<Surah> surahs,
    required List<Reciter> reciters,
    Map<String, String>? warshVerses,
  }) {
    _surahs = surahs;
    _reciters = reciters;
    if (warshVerses != null) {
      _warshVerses = warshVerses;
      _warshLoaded = true;
    }
    _buildPageCache();
    _loaded = true;
  }

  String getAyahText(int surahId, Ayah ayah, QuranRiwayah riwayah) {
    if (riwayah == QuranRiwayah.warsh && _warshLoaded) {
      return _warshVerses['$surahId:${ayah.numberInSurah}'] ?? ayah.text;
    }
    return ayah.text;
  }

  List<Reciter> recitersFor(QuranRiwayah riwayah) {
    final filtered = _reciters.where((r) => r.riwayah == riwayah).toList();
    return filtered.isNotEmpty ? filtered : _reciters;
  }

  void _buildPageCache() {
    _pageCache.clear();
    for (final surah in _surahs) {
      for (final ayah in surah.ayahs) {
        _pageCache
            .putIfAbsent(ayah.page, () => [])
            .add(AyahSearchResult(surah: surah, ayah: ayah));
      }
    }
  }

  Surah? getSurah(int id) {
    for (final s in _surahs) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Returns all ayahs belonging to a specific Madinah Mushaf page (1..604) in O(1).
  List<AyahSearchResult> getAyahsForPage(int page) {
    return _pageCache[page] ?? const [];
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

  /// Shazam-for-Quran voice search: finds the most likely Ayahs matching a
  /// spoken Arabic phrase using normalized substring + fuzzy Levenshtein token matching.
  List<AyahSearchResult> voiceSearchAyahs(
    String spokenPhrase, {
    int limit = 10,
  }) {
    final normQuery = ArabicNormalizer.normalizeSpoken(spokenPhrase);
    final queryWords = ArabicNormalizer.splitWords(normQuery);
    if (queryWords.isEmpty) return const [];

    final scored = <(double, AyahSearchResult)>[];

    for (final surah in _surahs) {
      for (final ayah in surah.ayahs) {
        final normAyah = ArabicNormalizer.normalize(ayah.text);
        if (normAyah.contains(normQuery) && normQuery.length >= 4) {
          scored.add((2.0, AyahSearchResult(surah: surah, ayah: ayah)));
          continue;
        }

        final ayahWords = ArabicNormalizer.splitWords(normAyah);
        if (ayahWords.isEmpty) continue;

        var matched = 0.0;
        for (final qw in queryWords) {
          var bestWordSim = 0.0;
          for (final aw in ayahWords) {
            if (aw == qw) {
              bestWordSim = 1.0;
              break;
            }
            final sim = ArabicNormalizer.similarity(qw, aw);
            if (sim > bestWordSim) bestWordSim = sim;
          }
          if (bestWordSim >= 0.72) {
            matched += bestWordSim;
          }
        }

        final score = matched / queryWords.length;
        if (score >= 0.55) {
          scored.add((score, AyahSearchResult(surah: surah, ayah: ayah)));
        }
      }
    }

    scored.sort((a, b) => b.$1.compareTo(a.$1));
    return scored.take(limit).map((e) => e.$2).toList();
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
