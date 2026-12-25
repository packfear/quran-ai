import 'package:quran_ai/core/utils/arabic_normalizer.dart';
import 'package:quran_ai/data/models/quran_models.dart';

class SimilarAyahMatch {
  final Surah surah;
  final Ayah ayah;
  final double similarityScore;

  const SimilarAyahMatch({
    required this.surah,
    required this.ayah,
    required this.similarityScore,
  });
}

class MutashabihatService {
  /// Finds verses across the Quran that share high word-level similarity
  /// with [targetAyah] or a free-text Arabic [query].
  static List<SimilarAyahMatch> findSimilarToAyah({
    required List<Surah> surahs,
    required int targetSurahId,
    required Ayah targetAyah,
    int limit = 15,
  }) {
    final targetTokens = _tokens(targetAyah.text);
    if (targetTokens.length < 3) return const [];

    final matches = <SimilarAyahMatch>[];
    for (final surah in surahs) {
      for (final ayah in surah.ayahs) {
        if (surah.id == targetSurahId &&
            ayah.numberInSurah == targetAyah.numberInSurah) {
          continue;
        }
        final candidateTokens = _tokens(ayah.text);
        if (candidateTokens.length < 3) continue;

        final score = _jaccardSimilarity(targetTokens, candidateTokens);
        if (score >= 0.35) {
          matches.add(SimilarAyahMatch(
            surah: surah,
            ayah: ayah,
            similarityScore: score,
          ));
        }
      }
    }

    matches.sort((a, b) => b.similarityScore.compareTo(a.similarityScore));
    if (matches.length > limit) {
      return matches.sublist(0, limit);
    }
    return matches;
  }

  static List<SimilarAyahMatch> searchByPhrase({
    required List<Surah> surahs,
    required String phrase,
    int limit = 25,
  }) {
    final queryTokens = _tokens(phrase);
    if (queryTokens.isEmpty) return const [];

    final matches = <SimilarAyahMatch>[];
    for (final surah in surahs) {
      for (final ayah in surah.ayahs) {
        final ayahTokens = _tokens(ayah.text);
        final overlap = queryTokens.intersection(ayahTokens).length;
        if (overlap == 0) continue;
        final score = overlap / queryTokens.length;
        if (score >= 0.5) {
          matches.add(SimilarAyahMatch(
            surah: surah,
            ayah: ayah,
            similarityScore: score,
          ));
        }
      }
    }

    matches.sort((a, b) => b.similarityScore.compareTo(a.similarityScore));
    if (matches.length > limit) {
      return matches.sublist(0, limit);
    }
    return matches;
  }

  static Set<String> _tokens(String text) {
    final norm = ArabicNormalizer.normalize(text);
    return ArabicNormalizer.splitWords(norm).toSet();
  }

  static double _jaccardSimilarity(Set<String> a, Set<String> b) {
    final intersection = a.intersection(b).length;
    if (intersection == 0) return 0.0;
    final union = a.union(b).length;
    return intersection / union;
  }
}
