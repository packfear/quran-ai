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

  /// Continuously aligns [spokenText] across consecutive [ayahTexts]
  /// starting at [startAyahIndex], with automatic resynchronization to the
  /// next ayah and tolerance for extra/noisy spoken words.
  static MultiAyahAlignmentResult alignAcrossAyahs({
    required List<String> ayahTexts,
    required int startAyahIndex,
    required String spokenText,
  }) {
    final spokenWords = ArabicNormalizer.splitWords(
      ArabicNormalizer.normalizeSpoken(spokenText),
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

      final nextAyahWords = ayahIdx + 1 < ayahTexts.length
          ? ArabicNormalizer.splitWords(ayahTexts[ayahIdx + 1])
          : const <String>[];

      final ayahResults = <WordAlignmentResult>[];
      var i = 0;
      var jumpedToNextAyah = false;

      while (i < expectedWords.length) {
        final expected = expectedWords[i];
        if (spokenCursor >= spokenWords.length) {
          ayahResults.add(WordAlignmentResult(
            index: i,
            expectedWord: expected,
            status: WordMatchStatus.pending,
          ));
          i++;
          continue;
        }

        final spoken = spokenWords[spokenCursor];
        final sim = ArabicNormalizer.similarity(expected, spoken);

        if (sim >= 0.62) {
          ayahResults.add(WordAlignmentResult(
            index: i,
            expectedWord: expected,
            spokenWord: spoken,
            status: WordMatchStatus.correct,
          ));
          spokenCursor++;
          i++;
          continue;
        }

        // 1. Check if user jumped directly to the start of the NEXT ayah.
        if (nextAyahWords.isNotEmpty &&
            ArabicNormalizer.similarity(nextAyahWords[0], spoken) >= 0.72 &&
            (nextAyahWords.length == 1 ||
                (spokenCursor + 1 < spokenWords.length &&
                    ArabicNormalizer.similarity(
                          nextAyahWords[1],
                          spokenWords[spokenCursor + 1],
                        ) >=
                        0.65))) {
          while (i < expectedWords.length) {
            ayahResults.add(WordAlignmentResult(
              index: i,
              expectedWord: expectedWords[i],
              status: WordMatchStatus.missed,
            ));
            i++;
          }
          jumpedToNextAyah = true;
          break;
        }

        // 2. Look ahead 1-3 words in the current ayah to detect skipped words.
        var skippedMatchOffset = -1;
        for (var look = 1;
            look <= 3 && i + look < expectedWords.length;
            look++) {
          if (ArabicNormalizer.similarity(expectedWords[i + look], spoken) >=
              0.68) {
            skippedMatchOffset = look;
            break;
          }
        }
        if (skippedMatchOffset != -1) {
          for (var s = 0; s < skippedMatchOffset; s++) {
            ayahResults.add(WordAlignmentResult(
              index: i + s,
              expectedWord: expectedWords[i + s],
              status: WordMatchStatus.missed,
            ));
          }
          i += skippedMatchOffset;
          continue;
        }

        // 3. Look ahead 1 word in spokenWords to skip extra/noisy ASR words.
        if (spokenCursor + 1 < spokenWords.length &&
            ArabicNormalizer.similarity(
                  expected,
                  spokenWords[spokenCursor + 1],
                ) >=
                0.70) {
          spokenCursor++;
          continue;
        }

        // 4. Otherwise mark this word as mispronounced/wrong.
        ayahResults.add(WordAlignmentResult(
          index: i,
          expectedWord: expected,
          spokenWord: spoken,
          status: WordMatchStatus.wrong,
        ));
        spokenCursor++;
        i++;
      }

      perAyah[ayahIdx] = ayahResults;
      activeIndex = ayahIdx;

      final completedAyah =
          jumpedToNextAyah ||
          ayahResults.every((r) => r.status != WordMatchStatus.pending);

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
