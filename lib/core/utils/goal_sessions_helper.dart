import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/data/repositories/quran_repository.dart';

/// Helper utilities for computing real Quran-backed goal sessions,
/// formatted Arabic dates, and Uthmani preview snippets for GoalDetailScreen
/// and GoalSessionsScreen.
class GoalSessionsHelper {
  static const List<String> arabicDays = [
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static const List<String> arabicMonths = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  /// Converts Western ASCII digits to Arabic-Indic digits (e.g. 131 -> ١٣١).
  static String toArabicDigits(int value) {
    const digits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    return value
        .toString()
        .split('')
        .map((ch) {
          final code = ch.codeUnitAt(0) - 48;
          return (code >= 0 && code <= 9) ? digits[code] : ch;
        })
        .join();
  }

  /// Example: `17 ديسمبر`
  static String formatShortDate(DateTime dt) {
    return '${dt.day} ${arabicMonths[(dt.month - 1).clamp(0, 11)]}';
  }

  /// Example: `الثلاثاء 15 ديسمبر، 2026، 18:05`
  static String formatFullDateTime(DateTime dt, {int? hour, int? minute}) {
    final dayName = arabicDays[(dt.weekday - 1).clamp(0, 6)];
    final monthName = arabicMonths[(dt.month - 1).clamp(0, 11)];
    final hh = (hour ?? dt.hour).toString().padLeft(2, '0');
    final mm = (minute ?? dt.minute).toString().padLeft(2, '0');
    return '$dayName ${dt.day} $monthName، ${dt.year}، $hh:$mm';
  }

  /// Example: `15 ديسمبر إلى 14 فبراير`
  static String formatDateRange(DateTime start, DateTime end) {
    return '${formatShortDate(start)} إلى ${formatShortDate(end)}';
  }

  /// Shortens Uthmani ayah text for card preview lines.
  static String snippetForAyah(String text, {bool fromEnd = false, int maxWords = 5}) {
    final words = text
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '';
    if (words.length <= maxWords) return words.join(' ');
    if (fromEnd) {
      return '... ${words.sublist(words.length - maxWords).join(' ')}';
    }
    return '${words.take(maxWords).join(' ')} ...';
  }

  /// Removes leading `سورة ` prefix for compact session headers (e.g. `البقرة 131 - 193`).
  static String compactSurahName(String name) {
    return name.replaceFirst(RegExp(r'^سورة\s+'), '').trim();
  }

  /// Aligns [date] forward to the nearest Friday when [frequency] is `friday`.
  static DateTime alignStartDateForFrequency(
    DateTime date,
    SmartGoalFrequency frequency,
  ) {
    if (frequency != SmartGoalFrequency.friday) return date;
    final delta = (DateTime.friday - date.weekday + 7) % 7;
    return delta == 0 ? date : date.add(Duration(days: delta));
  }

  /// Builds real Quran sessions from [goal] and [repository].
  static List<GoalSessionItem> buildSessions({
    required SmartGoal goal,
    required QuranRepository repository,
    required DateTime now,
    int maxSessions = 60,
  }) {
    final startDate = alignStartDateForFrequency(
      goal.startDate ?? goal.createdAt,
      goal.frequency,
    );
    final stepDays = goal.frequency == SmartGoalFrequency.daily
        ? goal.intervalCount.clamp(1, 30)
        : 7 * goal.intervalCount.clamp(1, 30);

    final periodKey = goal.currentPeriodKey(now);
    final activeKeys = goal.progressPeriodKey == periodKey
        ? goal.completedAyahKeys
        : const <String>{};

    final chunks = <List<AyahSearchResult>>[];

    final usePageChunks = (goal.rangeMode == GoalRangeMode.quran ||
            goal.rangeMode == GoalRangeMode.pageRange) &&
        goal.portionUnit == GoalPortionUnit.page;

    if (usePageChunks) {
      final rangeStart = (goal.startPage ?? 1).clamp(1, 604);
      final rangeEnd = (goal.endPage ?? 604).clamp(rangeStart, 604);
      final step = goal.portionAmount.clamp(1, 604);

      if (!goal.reverseOrder) {
        for (var p = rangeStart; p <= rangeEnd; p += step) {
          final pEnd = (p + step - 1).clamp(rangeStart, rangeEnd);
          final items = <AyahSearchResult>[];
          for (var page = p; page <= pEnd; page++) {
            items.addAll(repository.getAyahsForPage(page));
          }
          if (items.isNotEmpty) chunks.add(items);
          if (chunks.length >= maxSessions) break;
        }
      } else {
        for (var pEnd = rangeEnd; pEnd >= rangeStart; pEnd -= step) {
          final pStart = (pEnd - step + 1).clamp(rangeStart, rangeEnd);
          final items = <AyahSearchResult>[];
          for (var page = pEnd; page >= pStart; page--) {
            items.addAll(repository.getAyahsForPage(page));
          }
          if (items.isNotEmpty) chunks.add(items);
          if (chunks.length >= maxSessions) break;
        }
      }
    } else {
      final pool = _collectAyahPool(goal, repository);
      if (pool.isNotEmpty) {
        final chunkSize = _resolveAyahsPerSession(goal, pool.length);
        for (var i = 0; i < pool.length; i += chunkSize) {
          final end = (i + chunkSize).clamp(0, pool.length);
          chunks.add(pool.sublist(i, end));
          if (chunks.length >= maxSessions) break;
        }
      }
    }

    // Fallback if repository has no matching ayahs (e.g. minimal test fixture).
    if (chunks.isEmpty) {
      final preview = GoalPlanPreview.calculate(
        rangeMode: goal.rangeMode,
        portionUnit: goal.portionUnit,
        portionAmount: goal.portionAmount,
        frequency: goal.frequency,
        intervalCount: goal.intervalCount,
        startDate: startDate,
        startPage: goal.startPage,
        endPage: goal.endPage,
        startAyah: goal.startAyah,
        endAyah: goal.endAyah,
        reverseOrder: goal.reverseOrder,
        sessionPreviewLimit: maxSessions.clamp(1, 20),
      );
      final sessions = <GoalSessionItem>[];
      var foundCurrent = false;
      for (final s in preview.sessions) {
        final manualDone = goal.manuallyCompletedSessions.contains(s.index) ||
            (s.index == 1 && goal.isCompletedForPeriod(now));
        final isCurrent = !manualDone && !foundCurrent;
        if (isCurrent) foundCurrent = true;
        sessions.add(
          GoalSessionItem(
            index: s.index,
            date: s.date,
            title: s.description,
            pageRangeLabel: goal.hasPageRange
                ? 'ص ${goal.startPage} - ${goal.endPage}'
                : 'ص ${goal.targetSurahId != null ? (repository.getSurah(goal.targetSurahId!)?.startPage ?? 1) : 1}',
            startSurahId: goal.targetSurahId ?? 1,
            startAyahNumber: goal.startAyah ?? 1,
            endSurahId: goal.targetSurahId ?? 1,
            endAyahNumber: goal.endAyah ?? goal.targetAyahCount,
            startAyahSnippet: '',
            endAyahSnippet: '',
            ayahKeys: const [],
            completedCount: manualDone ? 1 : 0,
            totalCount: 1,
            isCompleted: manualDone,
            isCurrent: isCurrent,
          ),
        );
      }
      return sessions;
    }

    final rawItems = <GoalSessionItem>[];
    var currentIndex = -1;
    final resume = goal.resumePosition(now);
    final resumeKey =
        resume != null ? '${resume.surahId}:${resume.ayahNumber}' : null;

    for (var i = 0; i < chunks.length; i++) {
      final chunk = chunks[i];
      final first = chunk.first;
      final last = chunk.last;
      final index = i + 1;
      final date = startDate.add(Duration(days: i * stepDays));

      final firstSurah = compactSurahName(first.surah.name);
      final lastSurah = compactSurahName(last.surah.name);
      final title = first.surah.id == last.surah.id
          ? (first.ayah.numberInSurah == last.ayah.numberInSurah
              ? '$firstSurah ${first.ayah.numberInSurah}'
              : '$firstSurah ${first.ayah.numberInSurah} - ${last.ayah.numberInSurah}')
          : '$firstSurah ${first.ayah.numberInSurah} - $lastSurah ${last.ayah.numberInSurah}';

      final pages = chunk.map((e) => e.ayah.page).toList()..sort();
      final minPage = pages.first;
      final maxPage = pages.last;
      final pageRangeLabel =
          minPage == maxPage ? 'ص $minPage' : 'ص $minPage - $maxPage';

      final keys = chunk
          .map((e) => '${e.surah.id}:${e.ayah.numberInSurah}')
          .toList();
      final readCount = keys.where((k) => activeKeys.contains(k)).length;
      final manualDone = goal.manuallyCompletedSessions.contains(index);
      final autoDone = keys.isNotEmpty && readCount >= keys.length;
      final isDone = manualDone || autoDone;

      final resumeIdx = resumeKey != null ? keys.indexOf(resumeKey) : -1;
      final progressByResume = (!isDone && resumeIdx >= 0) ? (resumeIdx + 1) : 0;
      final effectiveReadCount =
          readCount > progressByResume ? readCount : progressByResume;

      if (!isDone && currentIndex == -1) {
        currentIndex = i;
      }

      rawItems.add(
        GoalSessionItem(
          index: index,
          date: date,
          title: title,
          pageRangeLabel: pageRangeLabel,
          startSurahId: first.surah.id,
          startAyahNumber: first.ayah.numberInSurah,
          endSurahId: last.surah.id,
          endAyahNumber: last.ayah.numberInSurah,
          startAyahSnippet: snippetForAyah(first.ayah.text),
          endAyahSnippet: snippetForAyah(last.ayah.text, fromEnd: true),
          ayahKeys: keys,
          completedCount: isDone
              ? keys.length
              : effectiveReadCount.clamp(0, keys.length),
          totalCount: keys.length,
          isCompleted: isDone,
          isCurrent: false,
        ),
      );
    }

    if (currentIndex == -1 && rawItems.isNotEmpty) {
      return rawItems;
    }

    return [
      for (var i = 0; i < rawItems.length; i++)
        rawItems[i].copyWith(isCurrent: i == currentIndex),
    ];
  }

  static List<AyahSearchResult> _collectAyahPool(
    SmartGoal goal,
    QuranRepository repository,
  ) {
    final pool = <AyahSearchResult>[];

    if (goal.rangeMode == GoalRangeMode.ayahRange &&
        goal.targetSurahId != null) {
      final surah = repository.getSurah(goal.targetSurahId!);
      if (surah != null) {
        final s = goal.startAyah ?? 1;
        final e = goal.endAyah ?? surah.ayahs.length;
        for (final a in surah.ayahs) {
          if (a.numberInSurah >= s && a.numberInSurah <= e) {
            pool.add(AyahSearchResult(surah: surah, ayah: a));
          }
        }
      }
    } else if (goal.rangeMode == GoalRangeMode.surah &&
        goal.targetSurahId != null) {
      final surah = repository.getSurah(goal.targetSurahId!);
      if (surah != null) {
        for (final a in surah.ayahs) {
          pool.add(AyahSearchResult(surah: surah, ayah: a));
        }
      }
    } else if (goal.rangeMode == GoalRangeMode.juz && goal.targetJuz != null) {
      for (final s in repository.surahs) {
        for (final a in s.ayahs) {
          if (a.juz == goal.targetJuz) {
            pool.add(AyahSearchResult(surah: s, ayah: a));
          }
        }
      }
    } else if (goal.rangeMode == GoalRangeMode.pageRange &&
        goal.hasPageRange) {
      for (var p = goal.startPage!; p <= goal.endPage!; p++) {
        pool.addAll(repository.getAyahsForPage(p));
      }
    } else {
      for (final s in repository.surahs) {
        for (final a in s.ayahs) {
          pool.add(AyahSearchResult(surah: s, ayah: a));
        }
      }
    }

    if (goal.reverseOrder) {
      return pool.reversed.toList();
    }
    return pool;
  }

  static int _resolveAyahsPerSession(SmartGoal goal, int totalPool) {
    if (goal.portionUnit == GoalPortionUnit.ayah) {
      return goal.portionAmount.clamp(1, totalPool);
    }
    if (goal.portionUnit == GoalPortionUnit.surah &&
        (goal.rangeMode == GoalRangeMode.surah ||
            goal.rangeMode == GoalRangeMode.ayahRange)) {
      return totalPool;
    }
    final approxPages = goal.portionAmount * goal.portionUnit.approxPagesPerUnit;
    final approxAyahs = (approxPages * (6236.0 / 604.0)).round();
    return approxAyahs.clamp(1, totalPool);
  }
}
