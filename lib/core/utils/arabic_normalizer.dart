import 'dart:math';

enum WordMatchStatus { pending, correct, wrong, missed }

class WordAlignmentResult {
  final int index;
  final String expectedWord;
  final String? spokenWord;
  final WordMatchStatus status;

  const WordAlignmentResult({
    required this.index,
    required this.expectedWord,
    this.spokenWord,
    required this.status,
  });
}

class ArabicNormalizer {
  static final RegExp _diacriticsRegex = RegExp(
    r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640\uFEFF]',
  );
  static final RegExp _nonArabicSpaceRegex = RegExp(r'[^\u0621-\u064A\s]');
  static final RegExp _multiSpaceRegex = RegExp(r'\s+');

  /// Normalizes Arabic/Uthmani Quran text for reliable fuzzy matching.
  static String normalize(String input) {
    var text = input.replaceAll(_diacriticsRegex, '');
    text = text
        .replaceAll('ٱ', 'ا')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي');
    text = text.replaceAll(_nonArabicSpaceRegex, ' ');
    text = text.replaceAll(_multiSpaceRegex, ' ').trim();
    return text;
  }

  /// Normalizes ASR spoken text including common Muqatta'at letter spellings.
  static String normalizeSpoken(String input) {
    var text = normalize(input);
    const muqattaatMap = {
      'الف لام ميم صاد': 'المص',
      'الف لام ميم را': 'المر',
      'الف لام ميم': 'الم',
      'الف لام را': 'الر',
      'كاف ها يا عين صاد': 'كهيعص',
      'طا سين ميم': 'طسم',
      'طا سين': 'طس',
      'طا ها': 'طه',
      'يا سين': 'يس',
      'حا ميم': 'حم',
      'عين سين قاف': 'عسق',
    };
    for (final entry in muqattaatMap.entries) {
      text = text.replaceAll(entry.key, entry.value);
    }
    return text;
  }

  static List<String> splitWords(String input) {
    final trimmed = input.replaceAll('\uFEFF', '').trim();
    if (trimmed.isEmpty) return const [];
    return trimmed.split(_multiSpaceRegex);
  }

  /// True for Quranic pause marks and symbols (e.g. ۖ, ۗ, ۘ, ۙ, ۚ, ۛ, ۜ, ۞, ۩, *)
  /// that are displayed in the Mushaf but not spoken aloud.
  static bool isNonSpokenMark(String rawWord) {
    return normalize(rawWord).isEmpty;
  }

  static int levenshtein(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    final prev = List<int>.generate(b.length + 1, (i) => i);
    final curr = List<int>.filled(b.length + 1, 0);

    for (var i = 0; i < a.length; i++) {
      curr[0] = i + 1;
      for (var j = 0; j < b.length; j++) {
        final cost = a[i] == b[j] ? 0 : 1;
        curr[j + 1] = min(
          min(curr[j] + 1, prev[j + 1] + 1),
          prev[j] + cost,
        );
      }
      for (var j = 0; j <= b.length; j++) {
        prev[j] = curr[j];
      }
    }
    return prev[b.length];
  }

  static double similarity(String a, String b) {
    final na = normalize(a);
    final nb = normalize(b);
    if (na.isEmpty && nb.isEmpty) return 1.0;
    if (na.isEmpty || nb.isEmpty) return 0.0;
    if (na == nb) return 1.0;
    final maxLen = max(na.length, nb.length);
    final dist = levenshtein(na, nb);
    return 1.0 - (dist / maxLen);
  }
}

class _IndexedExpectedWord {
  final int ayahIndex;
  final int wordIndexInAyah;
  final String rawWord;
  final String normalizedWord;

  const _IndexedExpectedWord({
    required this.ayahIndex,
    required this.wordIndexInAyah,
    required this.rawWord,
    required this.normalizedWord,
  });
}

class RecitationAligner {
  static List<WordAlignmentResult> align({
    required String expectedUthmaniText,
    required String spokenText,
  }) {
    final multi = alignAcrossAyahs(
      ayahTexts: [expectedUthmaniText],
      startAyahIndex: 0,
      spokenText: spokenText,
    );
    return multi.alignments[0] ??
        ArabicNormalizer.splitWords(expectedUthmaniText)
            .asMap()
            .entries
            .map(
              (e) => WordAlignmentResult(
                index: e.key,
                expectedWord: e.value,
                status: WordMatchStatus.pending,
              ),
            )
            .toList();
  }

  /// Global Dynamic Programming (Needleman-Wunsch / Levenshtein) alignment
  /// across consecutive [ayahTexts] starting at [startAyahIndex].
  ///
  /// - `similarity >= 0.70` -> [WordMatchStatus.correct] (Green)
  /// - `similarity < 0.70` substitution -> [WordMatchStatus.wrong] (Yellow)
  /// - skipped expected word -> [WordMatchStatus.missed] (Red)
  /// - extra/noisy spoken word -> skipped without breaking alignment
  static MultiAyahAlignmentResult alignAcrossAyahs({
    required List<String> ayahTexts,
    required int startAyahIndex,
    required String spokenText,
    int maxAyahWindow = 6,
  }) {
    final spokenWords = ArabicNormalizer.splitWords(
      ArabicNormalizer.normalizeSpoken(spokenText),
    );
    if (spokenWords.isEmpty || startAyahIndex >= ayahTexts.length) {
      return MultiAyahAlignmentResult(
        alignments: const {},
        activeAyahIndex: startAyahIndex,
      );
    }

    final expectedFlat = <_IndexedExpectedWord>[];
    final ayahRawWords = <int, List<String>>{};
    final endAyah = min(ayahTexts.length, startAyahIndex + maxAyahWindow);

    for (var aIdx = startAyahIndex; aIdx < endAyah; aIdx++) {
      final words = ArabicNormalizer.splitWords(ayahTexts[aIdx]);
      ayahRawWords[aIdx] = words;
      for (var wIdx = 0; wIdx < words.length; wIdx++) {
        if (ArabicNormalizer.isNonSpokenMark(words[wIdx])) continue;
        expectedFlat.add(
          _IndexedExpectedWord(
            ayahIndex: aIdx,
            wordIndexInAyah: wIdx,
            rawWord: words[wIdx],
            normalizedWord: ArabicNormalizer.normalize(words[wIdx]),
          ),
        );
      }
    }

    final n = expectedFlat.length;
    final m = spokenWords.length;
    if (n == 0) {
      return MultiAyahAlignmentResult(
        alignments: const {},
        activeAyahIndex: startAyahIndex,
      );
    }

    // DP matrix: dp[i][j] = min cost to align expected[0..i-1] with spoken[0..j-1]
    const double delCost = 1.1; // missed expected word
    const double insCost = 1.0; // extra/noisy spoken word

    final dp = List.generate(n + 1, (_) => List<double>.filled(m + 1, 0.0));
    // op: 1 = diag (match/sub), 2 = up (delete/missed expected), 3 = left (insert/extra spoken)
    final op = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));

    for (var i = 1; i <= n; i++) {
      dp[i][0] = i * delCost;
      op[i][0] = 2;
    }
    for (var j = 1; j <= m; j++) {
      dp[0][j] = j * insCost;
      op[0][j] = 3;
    }

    for (var i = 1; i <= n; i++) {
      final expNorm = expectedFlat[i - 1].normalizedWord;
      for (var j = 1; j <= m; j++) {
        final spkNorm = spokenWords[j - 1];
        final sim = _fastSimilarity(expNorm, spkNorm);
        final subCost = sim >= 0.70
            ? 0.0
            : (sim >= 0.35 ? 0.85 : 1.5);

        final diag = dp[i - 1][j - 1] + subCost;
        final up = dp[i - 1][j] + delCost;
        final left = dp[i][j - 1] + insCost;

        if (diag <= up && diag <= left) {
          dp[i][j] = diag;
          op[i][j] = 1;
        } else if (up <= left) {
          dp[i][j] = up;
          op[i][j] = 2;
        } else {
          dp[i][j] = left;
          op[i][j] = 3;
        }
      }
    }

    // Semi-global prefix alignment: find best end row i for column m
    var bestI = 1;
    var bestScore = double.infinity;
    for (var i = 1; i <= n; i++) {
      if (dp[i][m] <= bestScore) {
        bestScore = dp[i][m];
        bestI = i;
      }
    }

    // Backtrack from (bestI, m)
    final alignedExpected = List<WordMatchStatus>.filled(
      n,
      WordMatchStatus.pending,
    );
    final alignedSpoken = List<String?>.filled(n, null);
    final spokenEndAtExpected = List<int>.filled(n + 1, 0);

    var ci = bestI;
    var cj = m;
    while (ci > 0 || cj > 0) {
      final step = op[ci][cj];
      if (step == 1 && ci > 0 && cj > 0) {
        spokenEndAtExpected[ci] = cj;
        final sim = _fastSimilarity(
          expectedFlat[ci - 1].normalizedWord,
          spokenWords[cj - 1],
        );
        alignedExpected[ci - 1] =
            sim >= 0.70 ? WordMatchStatus.correct : WordMatchStatus.wrong;
        alignedSpoken[ci - 1] = spokenWords[cj - 1];
        ci--;
        cj--;
      } else if (step == 2 && ci > 0) {
        spokenEndAtExpected[ci] = cj;
        alignedExpected[ci - 1] = WordMatchStatus.missed;
        ci--;
      } else if (cj > 0) {
        cj--;
      } else {
        break;
      }
    }

    // Build per-ayah results for touched ayahs, preserving non-spoken marks at exact indices
    final perAyah = <int, List<WordAlignmentResult>>{};
    final lastTouchedAyah = expectedFlat[bestI - 1].ayahIndex;

    final alignedByKey = <String, ({WordMatchStatus status, String? spoken})>{};
    for (var i = 0; i < n; i++) {
      final item = expectedFlat[i];
      if (item.ayahIndex > lastTouchedAyah) break;
      alignedByKey['${item.ayahIndex}:${item.wordIndexInAyah}'] = (
        status: alignedExpected[i],
        spoken: alignedSpoken[i],
      );
    }

    for (var aIdx = startAyahIndex; aIdx <= lastTouchedAyah; aIdx++) {
      final words = ayahRawWords[aIdx] ?? const [];
      final results = <WordAlignmentResult>[];
      var lastSeenNonPending = false;
      for (var wIdx = 0; wIdx < words.length; wIdx++) {
        final raw = words[wIdx];
        if (ArabicNormalizer.isNonSpokenMark(raw)) {
          results.add(
            WordAlignmentResult(
              index: wIdx,
              expectedWord: raw,
              status: lastSeenNonPending
                  ? WordMatchStatus.correct
                  : WordMatchStatus.pending,
            ),
          );
        } else {
          final entry = alignedByKey['$aIdx:$wIdx'];
          final status = entry?.status ?? WordMatchStatus.pending;
          if (status != WordMatchStatus.pending) {
            lastSeenNonPending = true;
          }
          results.add(
            WordAlignmentResult(
              index: wIdx,
              expectedWord: raw,
              spokenWord: entry?.spoken,
              status: status,
            ),
          );
        }
      }
      perAyah[aIdx] = results;
    }

    // Advance activeAyahIndex to next ayah if lastTouchedAyah is completely aligned
    var activeIndex = lastTouchedAyah;
    final lastList = perAyah[lastTouchedAyah];
    if (lastList != null &&
        lastList.every((w) => w.status != WordMatchStatus.pending) &&
        lastTouchedAyah + 1 < ayahTexts.length) {
      activeIndex = lastTouchedAyah + 1;
    }

    var consumedWordsBeforeActive = 0;
    if (activeIndex > startAyahIndex) {
      var boundary = bestI;
      for (var i = 0; i < bestI; i++) {
        if (expectedFlat[i].ayahIndex == activeIndex) {
          boundary = i;
          break;
        }
      }
      consumedWordsBeforeActive = spokenEndAtExpected[boundary];
    }

    return MultiAyahAlignmentResult(
      alignments: perAyah,
      activeAyahIndex: activeIndex,
      consumedWordsBeforeActive: consumedWordsBeforeActive,
    );
  }

  static double _fastSimilarity(String na, String nb) {
    if (na.isEmpty && nb.isEmpty) return 1.0;
    if (na.isEmpty || nb.isEmpty) return 0.0;
    if (na == nb) return 1.0;
    final maxLen = max(na.length, nb.length);
    final dist = ArabicNormalizer.levenshtein(na, nb);
    return 1.0 - (dist / maxLen);
  }
}

class MultiAyahAlignmentResult {
  final Map<int, List<WordAlignmentResult>> alignments;
  final int activeAyahIndex;
  final int consumedWordsBeforeActive;

  const MultiAyahAlignmentResult({
    required this.alignments,
    required this.activeAyahIndex,
    this.consumedWordsBeforeActive = 0,
  });
}
