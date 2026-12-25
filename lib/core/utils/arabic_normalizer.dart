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
    r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]',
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

  static List<String> splitWords(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return const [];
    return trimmed.split(_multiSpaceRegex);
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

class RecitationAligner {
  /// Aligns [spokenText] against [expectedUthmaniText] word-by-word.
  /// Detects correct words, wrong words, and skipped/missed words.
  static List<WordAlignmentResult> align({
    required String expectedUthmaniText,
    required String spokenText,
  }) {
    final expectedWords = ArabicNormalizer.splitWords(expectedUthmaniText);
    final spokenWords = ArabicNormalizer.splitWords(
      ArabicNormalizer.normalize(spokenText),
    );

    if (spokenWords.isEmpty) {
      return List.generate(
        expectedWords.length,
        (i) => WordAlignmentResult(
          index: i,
          expectedWord: expectedWords[i],
          status: WordMatchStatus.pending,
        ),
      );
    }

    final results = <WordAlignmentResult>[];
    var spokenCursor = 0;

    for (var i = 0; i < expectedWords.length; i++) {
      final expected = expectedWords[i];
      if (spokenCursor >= spokenWords.length) {
        results.add(WordAlignmentResult(
          index: i,
          expectedWord: expected,
          status: WordMatchStatus.pending,
        ));
        continue;
      }

      final spoken = spokenWords[spokenCursor];
      final sim = ArabicNormalizer.similarity(expected, spoken);

      if (sim >= 0.65) {
        results.add(WordAlignmentResult(
          index: i,
          expectedWord: expected,
          spokenWord: spoken,
          status: WordMatchStatus.correct,
        ));
        spokenCursor++;
      } else {
        // Look ahead 1-2 words in expected text to see if user skipped a word.
        var skippedMatchIndex = -1;
        for (var look = 1; look <= 2 && i + look < expectedWords.length; look++) {
          if (ArabicNormalizer.similarity(expectedWords[i + look], spoken) >= 0.7) {
            skippedMatchIndex = i + look;
            break;
          }
        }

        if (skippedMatchIndex != -1) {
          results.add(WordAlignmentResult(
            index: i,
            expectedWord: expected,
            status: WordMatchStatus.missed,
          ));
        } else {
          results.add(WordAlignmentResult(
            index: i,
            expectedWord: expected,
            spokenWord: spoken,
            status: WordMatchStatus.wrong,
          ));
          spokenCursor++;
        }
      }
    }

    return results;
  }

  /// Continuously aligns [spokenText] across multiple consecutive [ayahTexts]
  /// starting at [startAyahIndex]. Returns per-ayah alignments and the
  /// updated active ayah index.
  static MultiAyahAlignmentResult alignAcrossAyahs({
    required List<String> ayahTexts,
    required int startAyahIndex,
    required String spokenText,
  }) {
    final spokenWords = ArabicNormalizer.splitWords(
      ArabicNormalizer.normalize(spokenText),
    );
    final perAyah = <int, List<WordAlignmentResult>>{};
    var spokenCursor = 0;
    var activeIndex = startAyahIndex;

    for (var offset = 0;
        startAyahIndex + offset < ayahTexts.length;
        offset++) {
      final ayahIdx = startAyahIndex + offset;
      final expectedWords = ArabicNormalizer.splitWords(ayahTexts[ayahIdx]);
      if (spokenCursor >= spokenWords.length) break;

      final ayahResults = <WordAlignmentResult>[];
      var completedAyah = true;

      for (var i = 0; i < expectedWords.length; i++) {
        final expected = expectedWords[i];
        if (spokenCursor >= spokenWords.length) {
          ayahResults.add(WordAlignmentResult(
            index: i,
            expectedWord: expected,
            status: WordMatchStatus.pending,
          ));
          completedAyah = false;
          continue;
        }

        final spoken = spokenWords[spokenCursor];
        final sim = ArabicNormalizer.similarity(expected, spoken);

        if (sim >= 0.65) {
          ayahResults.add(WordAlignmentResult(
            index: i,
            expectedWord: expected,
            spokenWord: spoken,
            status: WordMatchStatus.correct,
          ));
          spokenCursor++;
        } else {
          var skippedMatchIndex = -1;
          for (var look = 1;
              look <= 2 && i + look < expectedWords.length;
              look++) {
            if (ArabicNormalizer.similarity(expectedWords[i + look], spoken) >=
                0.7) {
              skippedMatchIndex = i + look;
              break;
            }
          }

          if (skippedMatchIndex != -1) {
            ayahResults.add(WordAlignmentResult(
              index: i,
              expectedWord: expected,
              status: WordMatchStatus.missed,
            ));
          } else {
            ayahResults.add(WordAlignmentResult(
              index: i,
              expectedWord: expected,
              spokenWord: spoken,
              status: WordMatchStatus.wrong,
            ));
            spokenCursor++;
          }
        }
      }

      perAyah[ayahIdx] = ayahResults;
      activeIndex = ayahIdx;

      if (completedAyah &&
          spokenCursor < spokenWords.length &&
          ayahIdx + 1 < ayahTexts.length) {
        activeIndex = ayahIdx + 1;
      } else if (!completedAyah) {
        break;
      }
    }

    return MultiAyahAlignmentResult(
      alignments: perAyah,
      activeAyahIndex: activeIndex,
    );
  }
}

class MultiAyahAlignmentResult {
  final Map<int, List<WordAlignmentResult>> alignments;
  final int activeAyahIndex;

  const MultiAyahAlignmentResult({
    required this.alignments,
    required this.activeAyahIndex,
  });
}
