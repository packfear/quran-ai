import 'package:flutter/material.dart';
import 'package:quran_ai/data/models/quran_models.dart';

/// Supported color-coded Tajweed rule categories.
enum TajweedRule {
  none,
  ghunnah,
  idgham,
  ikhfaIqlab,
  qalqalah,
  madd;

  String get labelAr => switch (this) {
        TajweedRule.none => 'عادي',
        TajweedRule.ghunnah => 'غنة',
        TajweedRule.idgham => 'إدغام',
        TajweedRule.ikhfaIqlab => 'إخفاء وإقلاب',
        TajweedRule.qalqalah => 'قلقلة',
        TajweedRule.madd => 'مد',
      };

  Color color({required bool isDark}) => switch (this) {
        TajweedRule.none =>
          isDark ? const Color(0xFFF0F2ED) : const Color(0xFF1D2621),
        TajweedRule.ghunnah =>
          isDark ? const Color(0xFF4DD0B8) : const Color(0xFF00796B),
        TajweedRule.idgham =>
          isDark ? const Color(0xFF64B5F6) : const Color(0xFF1565C0),
        TajweedRule.ikhfaIqlab =>
          isDark ? const Color(0xFFCE93D8) : const Color(0xFF7B1FA2),
        TajweedRule.qalqalah =>
          isDark ? const Color(0xFFFFB74D) : const Color(0xFFD84315),
        TajweedRule.madd =>
          isDark ? const Color(0xFFEF9A9A) : const Color(0xFFC62828),
      };
}

class TajweedSegment {
  final String text;
  final TajweedRule rule;

  const TajweedSegment(this.text, this.rule);
}

/// Lightweight offline Unicode rule-based Tajweed analyzer for Uthmani text.
/// Preserves the exact original input characters (never drops or reorders glyphs).
class TajweedColorizer {
  static final Map<String, List<TajweedSegment>> _cache = {};

  static const Set<String> _qalqalahLetters = {'ق', 'ط', 'ب', 'ج', 'د'};
  static const Set<String> _idghamLetters = {'ي', 'ر', 'م', 'ل', 'و', 'ن'};
  static const Set<String> _ikhfaLetters = {
    'ت',
    'ث',
    'ج',
    'د',
    'ذ',
    'ز',
    'س',
    'ش',
    'ص',
    'ض',
    'ط',
    'ظ',
    'ف',
    'ق',
    'ك',
  };
  static const Set<String> _maddLetters = {'ا', 'و', 'ي', 'ى', 'ٰ'};

  static const String _shaddah = '\u0651';
  static const String _sukun = '\u0652';
  static const String _uthmaniSukun = '\u06E1';
  static const String _maddah = '\u0653';
  static const String _smallHighMeem = '\u06E2';
  static const String _superscriptAlef = '\u0670';
  static const Set<String> _tanween = {'\u064B', '\u064C', '\u064D'};
  static const Set<String> _vowels = {
    '\u064E', // Fatha
    '\u064F', // Damma
    '\u0650', // Kasra
  };

  static bool _isCombiningMark(int codeUnit) {
    return (codeUnit >= 0x0610 && codeUnit <= 0x061A) ||
        (codeUnit >= 0x064B && codeUnit <= 0x065F) ||
        codeUnit == 0x0670 ||
        (codeUnit >= 0x06D6 && codeUnit <= 0x06ED);
  }

  /// Splits [text] into base-letter clusters (each base char + its trailing marks).
  static List<String> _splitClusters(String text) {
    final clusters = <String>[];
    final len = text.length;
    var i = 0;
    while (i < len) {
      final start = i;
      i++;
      while (i < len && _isCombiningMark(text.codeUnitAt(i))) {
        i++;
      }
      clusters.add(text.substring(start, i));
    }
    return clusters;
  }

  static bool _isWhitespace(String cluster) =>
      cluster.trim().isEmpty;

  static int? _nextLetterIndex(
    List<String> clusters,
    int fromIndex, {
    bool skipTanweenCarrier = false,
  }) {
    var skippedCarrier = false;
    for (var i = fromIndex + 1; i < clusters.length; i++) {
      final c = clusters[i];
      if (_isWhitespace(c)) continue;
      final code = c.codeUnitAt(0);
      if (!_isArabicLetter(code)) continue;
      if (skipTanweenCarrier && !skippedCarrier) {
        final base = c[0];
        if ((base == 'ا' || base == 'ى') &&
            !_hasVowel(c) &&
            !_hasShaddah(c) &&
            !_hasSukun(c)) {
          skippedCarrier = true;
          continue;
        }
      }
      return i;
    }
    return null;
  }

  static bool _isArabicLetter(int codeUnit) {
    return (codeUnit >= 0x0621 && codeUnit <= 0x063A) ||
        (codeUnit >= 0x0641 && codeUnit <= 0x064A) ||
        codeUnit == 0x0671;
  }

  static bool _hasSukun(String cluster) =>
      cluster.contains(_sukun) || cluster.contains(_uthmaniSukun);

  static bool _hasTanween(String cluster) =>
      _tanween.any(cluster.contains);

  static bool _hasShaddah(String cluster) =>
      cluster.contains(_shaddah);

  static bool _hasVowel(String cluster) =>
      _vowels.any(cluster.contains);

  /// Analyzes [text] and returns ordered [TajweedSegment]s whose concatenation
  /// equals [text]. Supports Hafs vs. Warsh distinctions (e.g., Badal madd
  /// including combining hamza `\u0654` and extended madd indicators in Warsh).
  static List<TajweedSegment> analyze(
    String text, {
    QuranRiwayah riwayah = QuranRiwayah.hafs,
  }) {
    if (text.isEmpty) return const [];
    final cacheKey = '${riwayah.name}:$text';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    final clusters = _splitClusters(text);
    final rules = List<TajweedRule>.filled(clusters.length, TajweedRule.none);

    for (var i = 0; i < clusters.length; i++) {
      final cluster = clusters[i];
      if (_isWhitespace(cluster)) continue;
      final base = cluster[0];

      // 1. Explicit Maddah mark (ٓ) -> Madd (Lazim / Muttasil / Munfasil)
      if (cluster.contains(_maddah)) {
        rules[i] = TajweedRule.madd;
        continue;
      }

      // 2. Ghunnah: Shaddah on Noon or Meem
      if ((base == 'ن' || base == 'م') && _hasShaddah(cluster)) {
        rules[i] = TajweedRule.ghunnah;
        continue;
      }

      // 3. Iqlab marker (small high Meem ۢ)
      if (cluster.contains(_smallHighMeem)) {
        rules[i] = TajweedRule.ikhfaIqlab;
        continue;
      }

      // 4. Qalqalah: Qaf, Taa, Baa, Jeem, Dal with sukun
      if (_qalqalahLetters.contains(base) && _hasSukun(cluster)) {
        rules[i] = TajweedRule.qalqalah;
        continue;
      }

      // 5. Noon sakinah / Tanween rules looking ahead to the next letter
      final isNoonSakinah = base == 'ن' &&
          (_hasSukun(cluster) || (!_hasVowel(cluster) && !_hasShaddah(cluster)));
      final isTanween = _hasTanween(cluster);
      if (isNoonSakinah || isTanween) {
        final nextIdx = _nextLetterIndex(
          clusters,
          i,
          skipTanweenCarrier: isTanween,
        );
        if (nextIdx != null) {
          final nextBase = clusters[nextIdx][0];
          if (nextBase == 'ب') {
            rules[i] = TajweedRule.ikhfaIqlab;
            continue;
          } else if (_idghamLetters.contains(nextBase)) {
            rules[i] = TajweedRule.idgham;
            continue;
          } else if (_ikhfaLetters.contains(nextBase)) {
            rules[i] = TajweedRule.ikhfaIqlab;
            continue;
          }
        }
      }

      // 6. Meem sakinah Ikhfa Shafawi / Idgham Shafawi
      if (base == 'م' && _hasSukun(cluster)) {
        final nextIdx = _nextLetterIndex(clusters, i);
        if (nextIdx != null) {
          final nextBase = clusters[nextIdx][0];
          if (nextBase == 'ب') {
            rules[i] = TajweedRule.ikhfaIqlab;
            continue;
          } else if (nextBase == 'م') {
            rules[i] = TajweedRule.idgham;
            continue;
          }
        }
      }

      // 7. Warsh-specific highlight: Madd Al-Badal (hamzah followed by madd letter)
      if (riwayah == QuranRiwayah.warsh && _maddLetters.contains(base)) {
        if (i > 0) {
          final prevCluster = clusters[i - 1];
          final prevBase = prevCluster[0];
          final prevIsHamza = prevBase == 'ء' ||
              prevBase == 'أ' ||
              prevBase == 'إ' ||
              prevBase == 'آ' ||
              prevCluster.contains('\u0654');
          if (prevIsHamza) {
            rules[i] = TajweedRule.madd;
            continue;
          }
        }
      }

      // 8. Superscript Alef (dagger alef) as subtle Madd highlight
      if (cluster.contains(_superscriptAlef)) {
        rules[i] = TajweedRule.madd;
      }
    }

    // Merge adjacent clusters sharing the same rule for minimal TextSpan count.
    final segments = <TajweedSegment>[];
    var currentRule = rules.first;
    final buffer = StringBuffer(clusters.first);
    for (var i = 1; i < clusters.length; i++) {
      if (rules[i] == currentRule) {
        buffer.write(clusters[i]);
      } else {
        segments.add(TajweedSegment(buffer.toString(), currentRule));
        buffer.clear();
        buffer.write(clusters[i]);
        currentRule = rules[i];
      }
    }
    segments.add(TajweedSegment(buffer.toString(), currentRule));

    if (_cache.length > 800) {
      _cache.clear();
    }
    _cache[cacheKey] = segments;
    return segments;
  }

  /// Analyzes the full [words] sequence together (so cross-word rules like
  /// Idgham/Ikhfa work accurately) and returns per-word [TajweedSegment] lists.
  static List<List<TajweedSegment>> analyzeByWords(
    List<String> words, {
    QuranRiwayah riwayah = QuranRiwayah.hafs,
  }) {
    if (words.isEmpty) return const [];
    final joined = words.join(' ');
    final fullSegments = analyze(joined, riwayah: riwayah);
    final result = List<List<TajweedSegment>>.generate(
      words.length,
      (_) => <TajweedSegment>[],
    );

    var wordIdx = 0;
    for (final seg in fullSegments) {
      final parts = seg.text.split(' ');
      for (var p = 0; p < parts.length; p++) {
        final chunk = parts[p];
        if (chunk.isNotEmpty && wordIdx < result.length) {
          result[wordIdx].add(TajweedSegment(chunk, seg.rule));
        }
        if (p < parts.length - 1 && wordIdx < result.length - 1) {
          wordIdx++;
        }
      }
    }
    return result;
  }

  /// Converts pre-analyzed [segments] into styled [TextSpan]s.
  static List<TextSpan> spansFromSegments(
    List<TajweedSegment> segments, {
    required TextStyle baseStyle,
    required bool isDark,
    String suffix = '',
  }) {
    final spans = segments
        .map(
          (seg) => TextSpan(
            text: seg.text,
            style: seg.rule == TajweedRule.none
                ? baseStyle
                : baseStyle.copyWith(color: seg.rule.color(isDark: isDark)),
          ),
        )
        .toList();
    if (suffix.isNotEmpty) {
      spans.add(TextSpan(text: suffix, style: baseStyle));
    }
    return spans;
  }

  /// Builds styled [InlineSpan]s for [text] preserving the exact base style.
  static List<TextSpan> buildSpans(
    String text, {
    required QuranRiwayah riwayah,
    required TextStyle baseStyle,
    required bool isDark,
  }) {
    return spansFromSegments(
      analyze(text, riwayah: riwayah),
      baseStyle: baseStyle,
      isDark: isDark,
    );
  }
}
