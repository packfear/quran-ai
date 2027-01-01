class Ayah {
  final int numberInSurah;
  final int globalNumber;
  final String text;
  final int juz;
  final int page;

  const Ayah({
    required this.numberInSurah,
    required this.globalNumber,
    required this.text,
    required this.juz,
    required this.page,
  });

  factory Ayah.fromJson(Map<String, dynamic> json) {
    return Ayah(
      numberInSurah: json['n'] as int,
      globalNumber: json['g'] as int,
      text: json['t'] as String,
      juz: json['j'] as int,
      page: json['p'] as int,
    );
  }
}

class Surah {
  final int id;
  final String name;
  final String englishName;
  final String revelationType;
  final int startPage;
  final List<Ayah> ayahs;

  const Surah({
    required this.id,
    required this.name,
    required this.englishName,
    required this.revelationType,
    required this.startPage,
    required this.ayahs,
  });

  bool get isMeccan => revelationType.toLowerCase() == 'meccan';
  String get typeArabic => isMeccan ? 'مكية' : 'مدنية';

  static String cleanSurahName(String raw) {
    return raw
        .replaceAll('\u06e1', '\u0652') // Uthmani sukun -> standard sukun
        .replaceAll('\u0671', 'ا') // Alef Wasla -> Alef
        .replaceAll('ا\u0653', 'آ') // Alef + Maddah -> Alef Madda
        .replaceAll('\u0670', ''); // Superscript Alef
  }

  factory Surah.fromJson(Map<String, dynamic> json) {
    final rawAyahs = (json['ayahs'] as List<dynamic>)
        .map((e) => Ayah.fromJson(e as Map<String, dynamic>))
        .toList();
    return Surah(
      id: json['id'] as int,
      name: cleanSurahName(json['name'] as String),
      englishName: json['en'] as String,
      revelationType: json['type'] as String,
      startPage: json['page'] as int,
      ayahs: rawAyahs,
    );
  }
}

enum QuranRiwayah {
  hafs,
  warsh;

  String get label =>
      this == QuranRiwayah.warsh ? 'ورش عن نافع' : 'حفص عن عاصم';
}

class Reciter {
  final String id;
  final String nameAr;
  final String nameEn;
  final String style;
  final String baseUrl;
  final QuranRiwayah riwayah;

  const Reciter({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.style,
    required this.baseUrl,
    this.riwayah = QuranRiwayah.hafs,
  });

  String audioUrlFor(int surahId, int ayahNumber) {
    final s = surahId.toString().padLeft(3, '0');
    final a = ayahNumber.toString().padLeft(3, '0');
    return '$baseUrl$s$a.mp3';
  }

  factory Reciter.fromJson(Map<String, dynamic> json) {
    return Reciter(
      id: json['id'] as String,
      nameAr: json['nameAr'] as String,
      nameEn: json['nameEn'] as String,
      style: json['style'] as String,
      baseUrl: json['baseUrl'] as String,
      riwayah: json['riwayah'] == 'warsh'
          ? QuranRiwayah.warsh
          : QuranRiwayah.hafs,
    );
  }
}

enum MistakeType { wrongWord, missedWord }

class MistakeRecord {
  final String id;
  final int surahId;
  final String surahName;
  final int ayahNumber;
  final String expectedWord;
  final String? spokenWord;
  final MistakeType type;
  final DateTime createdAt;

  const MistakeRecord({
    required this.id,
    required this.surahId,
    required this.surahName,
    required this.ayahNumber,
    required this.expectedWord,
    this.spokenWord,
    required this.type,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'surahId': surahId,
        'surahName': surahName,
        'ayahNumber': ayahNumber,
        'expectedWord': expectedWord,
        'spokenWord': spokenWord,
        'type': type.name,
        'createdAt': createdAt.toIso8601String(),
      };

  factory MistakeRecord.fromJson(Map<String, dynamic> json) {
    return MistakeRecord(
      id: json['id'] as String,
      surahId: json['surahId'] as int,
      surahName: json['surahName'] as String,
      ayahNumber: json['ayahNumber'] as int,
      expectedWord: json['expectedWord'] as String,
      spokenWord: json['spokenWord'] as String?,
      type: (json['type'] as String) == 'missedWord'
          ? MistakeType.missedWord
          : MistakeType.wrongWord,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

enum BookmarkCategory {
  hifz,
  review,
  tadabbur,
  wird;

  String get label => switch (this) {
        BookmarkCategory.hifz => 'حفظ',
        BookmarkCategory.review => 'مراجعة',
        BookmarkCategory.tadabbur => 'تدبر',
        BookmarkCategory.wird => 'ورد',
      };
}

class BookmarkItem {
  final int surahId;
  final String surahName;
  final int ayahNumber;
  final int page;
  final BookmarkCategory category;
  final String? note;
  final DateTime createdAt;

  const BookmarkItem({
    required this.surahId,
    required this.surahName,
    required this.ayahNumber,
    required this.page,
    this.category = BookmarkCategory.wird,
    this.note,
    required this.createdAt,
  });

  BookmarkItem copyWith({
    BookmarkCategory? category,
    String? note,
    bool clearNote = false,
  }) {
    return BookmarkItem(
      surahId: surahId,
      surahName: surahName,
      ayahNumber: ayahNumber,
      page: page,
      category: category ?? this.category,
      note: clearNote ? null : (note ?? this.note),
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'surahId': surahId,
        'surahName': surahName,
        'ayahNumber': ayahNumber,
        'page': page,
        'category': category.name,
        'note': note,
        'createdAt': createdAt.toIso8601String(),
      };

  factory BookmarkItem.fromJson(Map<String, dynamic> json) {
    final catName = json['category'] as String?;
    final category = BookmarkCategory.values.firstWhere(
      (e) => e.name == catName,
      orElse: () => BookmarkCategory.wird,
    );
    return BookmarkItem(
      surahId: json['surahId'] as int,
      surahName: json['surahName'] as String,
      ayahNumber: json['ayahNumber'] as int,
      page: json['page'] as int,
      category: category,
      note: json['note'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

class ReminderSettings {
  final bool dailyEnabled;
  final int dailyHour;
  final int dailyMinute;
  final bool fridayKahfEnabled;
  final int fridayHour;
  final int fridayMinute;
  final bool weeklyReviewEnabled;
  final int weeklyWeekday; // DateTime.monday (1) .. DateTime.sunday (7)
  final int weeklyHour;
  final int weeklyMinute;

  const ReminderSettings({
    this.dailyEnabled = false,
    this.dailyHour = 20,
    this.dailyMinute = 30,
    this.fridayKahfEnabled = false,
    this.fridayHour = 9,
    this.fridayMinute = 0,
    this.weeklyReviewEnabled = false,
    this.weeklyWeekday = DateTime.thursday,
    this.weeklyHour = 19,
    this.weeklyMinute = 0,
  });

  ReminderSettings copyWith({
    bool? dailyEnabled,
    int? dailyHour,
    int? dailyMinute,
    bool? fridayKahfEnabled,
    int? fridayHour,
    int? fridayMinute,
    bool? weeklyReviewEnabled,
    int? weeklyWeekday,
    int? weeklyHour,
    int? weeklyMinute,
  }) {
    return ReminderSettings(
      dailyEnabled: dailyEnabled ?? this.dailyEnabled,
      dailyHour: dailyHour ?? this.dailyHour,
      dailyMinute: dailyMinute ?? this.dailyMinute,
      fridayKahfEnabled: fridayKahfEnabled ?? this.fridayKahfEnabled,
      fridayHour: fridayHour ?? this.fridayHour,
      fridayMinute: fridayMinute ?? this.fridayMinute,
      weeklyReviewEnabled: weeklyReviewEnabled ?? this.weeklyReviewEnabled,
      weeklyWeekday: weeklyWeekday ?? this.weeklyWeekday,
      weeklyHour: weeklyHour ?? this.weeklyHour,
      weeklyMinute: weeklyMinute ?? this.weeklyMinute,
    );
  }

  Map<String, dynamic> toJson() => {
        'dailyEnabled': dailyEnabled,
        'dailyHour': dailyHour,
        'dailyMinute': dailyMinute,
        'fridayKahfEnabled': fridayKahfEnabled,
        'fridayHour': fridayHour,
        'fridayMinute': fridayMinute,
        'weeklyReviewEnabled': weeklyReviewEnabled,
        'weeklyWeekday': weeklyWeekday,
        'weeklyHour': weeklyHour,
        'weeklyMinute': weeklyMinute,
      };

  factory ReminderSettings.fromJson(Map<String, dynamic> json) {
    return ReminderSettings(
      dailyEnabled: json['dailyEnabled'] as bool? ?? false,
      dailyHour: (json['dailyHour'] as num?)?.toInt() ?? 20,
      dailyMinute: (json['dailyMinute'] as num?)?.toInt() ?? 30,
      fridayKahfEnabled: json['fridayKahfEnabled'] as bool? ?? false,
      fridayHour: (json['fridayHour'] as num?)?.toInt() ?? 9,
      fridayMinute: (json['fridayMinute'] as num?)?.toInt() ?? 0,
      weeklyReviewEnabled: json['weeklyReviewEnabled'] as bool? ?? false,
      weeklyWeekday:
          (json['weeklyWeekday'] as num?)?.toInt() ?? DateTime.thursday,
      weeklyHour: (json['weeklyHour'] as num?)?.toInt() ?? 19,
      weeklyMinute: (json['weeklyMinute'] as num?)?.toInt() ?? 0,
    );
  }
}

class WeeklyAccuracyStats {
  final int correctWords;
  final int totalWords;

  const WeeklyAccuracyStats({
    required this.correctWords,
    required this.totalWords,
  });

  double get accuracyPercent => totalWords == 0
      ? 0.0
      : ((correctWords / totalWords) * 100).clamp(0.0, 100.0);

  Map<String, dynamic> toJson() => {
        'correctWords': correctWords,
        'totalWords': totalWords,
      };

  factory WeeklyAccuracyStats.fromJson(Map<String, dynamic> json) {
    return WeeklyAccuracyStats(
      correctWords: (json['correctWords'] as num?)?.toInt() ?? 0,
      totalWords: (json['totalWords'] as num?)?.toInt() ?? 0,
    );
  }
}

class SurahMistakeSummary {
  final int surahId;
  final String surahName;
  final int count;
  final int? topAyahNumber;

  const SurahMistakeSummary({
    required this.surahId,
    required this.surahName,
    required this.count,
    this.topAyahNumber,
  });
}

enum SmartGoalCategory { memorize, review, read }

enum SmartGoalFrequency { daily, friday, weekly }

enum GoalPortionUnit {
  ayah,
  page,
  rub,
  hizb,
  juz,
  surah;

  String get singularLabel => switch (this) {
        GoalPortionUnit.ayah => 'آية',
        GoalPortionUnit.page => 'صفحة',
        GoalPortionUnit.rub => 'ربع',
        GoalPortionUnit.hizb => 'حزب',
        GoalPortionUnit.juz => 'جزء',
        GoalPortionUnit.surah => 'سورة',
      };

  String formatAmount(int amount) {
    if (amount == 1) return singularLabel;
    if (amount == 2) {
      return switch (this) {
        GoalPortionUnit.ayah => 'آيتان',
        GoalPortionUnit.page => 'صفحتان',
        GoalPortionUnit.rub => 'ربعان',
        GoalPortionUnit.hizb => 'حزبان',
        GoalPortionUnit.juz => 'جزءان',
        GoalPortionUnit.surah => 'سورتان',
      };
    }
    final plural = switch (this) {
      GoalPortionUnit.ayah => 'آيات',
      GoalPortionUnit.page => 'صفحات',
      GoalPortionUnit.rub => 'أرباع',
      GoalPortionUnit.hizb => 'أحزاب',
      GoalPortionUnit.juz => 'أجزاء',
      GoalPortionUnit.surah => 'سور',
    };
    return '$amount ${amount <= 10 ? plural : singularLabel}';
  }

  /// Approximate page equivalent for session/duration calculation.
  double get approxPagesPerUnit => switch (this) {
        GoalPortionUnit.ayah => 604.0 / 6236.0,
        GoalPortionUnit.page => 1.0,
        GoalPortionUnit.rub => 604.0 / 240.0,
        GoalPortionUnit.hizb => 604.0 / 60.0,
        GoalPortionUnit.juz => 604.0 / 30.0,
        GoalPortionUnit.surah => 604.0 / 114.0,
      };
}

enum GoalRangeMode {
  quran,
  surah,
  juz,
  ayahRange,
  pageRange,
}

class GoalPlanSession {
  final int index;
  final DateTime date;
  final String description;

  const GoalPlanSession({
    required this.index,
    required this.date,
    required this.description,
  });
}

class GoalPlanPreview {
  final int totalSessions;
  final String portionSummary;
  final String durationLabel;
  final DateTime estimatedEndDate;
  final List<GoalPlanSession> sessions;

  const GoalPlanPreview({
    required this.totalSessions,
    required this.portionSummary,
    required this.durationLabel,
    required this.estimatedEndDate,
    required this.sessions,
  });

  static const List<String> _arabicMonths = [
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

  static String formatArabicDate(DateTime dt) =>
      '${dt.day} ${_arabicMonths[(dt.month - 1).clamp(0, 11)]}';

  static String formatDuration(int totalDays, DateTime endDate) {
    final months = totalDays ~/ 30;
    final days = totalDays % 30;
    final parts = <String>[];
    if (months > 0) {
      if (months == 1) {
        parts.add('شهر واحد');
      } else if (months == 2) {
        parts.add('شهران');
      } else if (months <= 10) {
        parts.add('$months أشهر');
      } else {
        parts.add('$months شهراً');
      }
    }
    if (days > 0 || parts.isEmpty) {
      if (days == 1) {
        parts.add('يوم واحد');
      } else if (days == 2) {
        parts.add('يومان');
      } else if (days <= 10 && days > 0) {
        parts.add('$days أيام');
      } else {
        parts.add('$days يوم');
      }
    }
    return '${parts.join(' ')} (${formatArabicDate(endDate)})';
  }

  static GoalPlanPreview calculate({
    required GoalRangeMode rangeMode,
    required GoalPortionUnit portionUnit,
    required int portionAmount,
    required SmartGoalFrequency frequency,
    required int intervalCount,
    required DateTime startDate,
    int? totalUnitsInRange,
    int? startPage,
    int? endPage,
    int? startAyah,
    int? endAyah,
    bool reverseOrder = false,
    String? rangeDisplayName,
    int sessionPreviewLimit = 60,
  }) {
    final safeAmount = portionAmount.clamp(1, 6236);
    final safeInterval = intervalCount.clamp(1, 30);
    final stepDays = frequency == SmartGoalFrequency.daily
        ? safeInterval
        : 7 * safeInterval;

    // Determine exact total in the chosen portion unit (pages or ayahs)
    double totalInSelectedUnit;
    if (rangeMode == GoalRangeMode.pageRange &&
        startPage != null &&
        endPage != null &&
        endPage >= startPage) {
      final totalPages = (endPage - startPage + 1).toDouble();
      totalInSelectedUnit = totalPages / portionUnit.approxPagesPerUnit;
    } else if (rangeMode == GoalRangeMode.ayahRange &&
        startAyah != null &&
        endAyah != null &&
        endAyah >= startAyah) {
      final totalAyahs = (endAyah - startAyah + 1).toDouble();
      totalInSelectedUnit = portionUnit == GoalPortionUnit.ayah
          ? totalAyahs
          : (totalAyahs * GoalPortionUnit.ayah.approxPagesPerUnit) /
              portionUnit.approxPagesPerUnit;
    } else if (totalUnitsInRange != null && totalUnitsInRange > 0) {
      // e.g. Surah or Juz exact ayah count passed by caller
      final totalAyahs = totalUnitsInRange.toDouble();
      totalInSelectedUnit = portionUnit == GoalPortionUnit.ayah
          ? totalAyahs
          : (totalAyahs * GoalPortionUnit.ayah.approxPagesPerUnit) /
              portionUnit.approxPagesPerUnit;
    } else if (rangeMode == GoalRangeMode.juz) {
      final juzPages = 604.0 / 30.0;
      totalInSelectedUnit = juzPages / portionUnit.approxPagesPerUnit;
    } else {
      // Whole Quran (604 pages)
      totalInSelectedUnit = 604.0 / portionUnit.approxPagesPerUnit;
    }

    final effectiveStartDate = frequency == SmartGoalFrequency.friday
        ? startDate.add(
            Duration(days: (DateTime.friday - startDate.weekday + 7) % 7),
          )
        : startDate;
    final totalSessions = (totalInSelectedUnit / safeAmount).ceil().clamp(1, 3650);
    final totalDays = (totalSessions * stepDays).clamp(1, 36500);
    final endDate =
        effectiveStartDate.add(Duration(days: (totalSessions - 1) * stepDays));

    final freqUnitLabel = switch (frequency) {
      SmartGoalFrequency.daily =>
        safeInterval == 1 ? 'يوم' : '$safeInterval أيام',
      SmartGoalFrequency.weekly =>
        safeInterval == 1 ? 'أسبوع' : '$safeInterval أسابيع',
      SmartGoalFrequency.friday =>
        safeInterval == 1 ? 'جمعة' : '$safeInterval جمعات',
    };
    final portionSummary =
        '${portionUnit.formatAmount(safeAmount)} / $freqUnitLabel';
    final durationLabel = formatDuration(totalDays, endDate);

    final previewCount = totalSessions.clamp(0, sessionPreviewLimit);
    final sessions = <GoalPlanSession>[];
    for (var i = 0; i < previewCount; i++) {
      final sessionDate = effectiveStartDate.add(Duration(days: i * stepDays));
      String desc;
      if (rangeMode == GoalRangeMode.pageRange &&
          startPage != null &&
          endPage != null &&
          portionUnit == GoalPortionUnit.page) {
        if (!reverseOrder) {
          final from = startPage + (i * safeAmount);
          final to = (from + safeAmount - 1).clamp(startPage, endPage);
          desc = from == to ? 'صفحة $from' : 'صفحة $from – $to';
        } else {
          final to = endPage - (i * safeAmount);
          final from = (to - safeAmount + 1).clamp(startPage, endPage);
          desc = from == to ? 'صفحة $from' : 'صفحة $to – $from';
        }
      } else if (rangeMode == GoalRangeMode.quran &&
          portionUnit == GoalPortionUnit.page) {
        if (!reverseOrder) {
          final from = 1 + (i * safeAmount);
          final to = (from + safeAmount - 1).clamp(1, 604);
          desc = from == to ? 'صفحة $from' : 'صفحة $from – $to';
        } else {
          final to = 604 - (i * safeAmount);
          final from = (to - safeAmount + 1).clamp(1, 604);
          desc = from == to ? 'صفحة $from' : 'صفحة $to – $from';
        }
      } else if (rangeMode == GoalRangeMode.ayahRange &&
          startAyah != null &&
          endAyah != null &&
          portionUnit == GoalPortionUnit.ayah) {
        final from = startAyah + (i * safeAmount);
        final to = (from + safeAmount - 1).clamp(startAyah, endAyah);
        final label = rangeDisplayName ?? '';
        desc = label.isNotEmpty
            ? '$label • آية $from – $to'
            : 'آية $from – $to';
      } else {
        desc = portionUnit.formatAmount(safeAmount);
      }
      sessions.add(
        GoalPlanSession(
          index: i + 1,
          date: sessionDate,
          description: desc,
        ),
      );
    }

    return GoalPlanPreview(
      totalSessions: totalSessions,
      portionSummary: portionSummary,
      durationLabel: durationLabel,
      estimatedEndDate: endDate,
      sessions: sessions,
    );
  }
}

class SmartGoal {
  final String id;
  final String title;
  final SmartGoalCategory category;
  final SmartGoalFrequency frequency;
  final int? targetSurahId;
  final int? targetJuz;
  final int? startAyah;
  final int? endAyah;
  final int? startPage;
  final int? endPage;
  final int portionAmount;
  final GoalPortionUnit portionUnit;
  final GoalRangeMode rangeMode;
  final int intervalCount;
  final DateTime? startDate;
  final bool reverseOrder;
  final int? reminderHour;
  final int? reminderMinute;
  final int? lastSurahId;
  final int? lastAyahNumber;
  final int targetAyahCount;
  final Set<String> completedAyahKeys;
  final Set<int> manuallyCompletedSessions;
  final String? progressPeriodKey;
  final List<String> completedPeriods;
  final String? lastCompletedKey;
  final DateTime createdAt;

  const SmartGoal({
    required this.id,
    required this.title,
    required this.category,
    required this.frequency,
    this.targetSurahId,
    this.targetJuz,
    this.startAyah,
    this.endAyah,
    this.startPage,
    this.endPage,
    this.portionAmount = 10,
    this.portionUnit = GoalPortionUnit.ayah,
    this.rangeMode = GoalRangeMode.quran,
    this.intervalCount = 1,
    this.startDate,
    this.reverseOrder = false,
    this.reminderHour,
    this.reminderMinute,
    this.lastSurahId,
    this.lastAyahNumber,
    this.targetAyahCount = 10,
    this.completedAyahKeys = const {},
    this.manuallyCompletedSessions = const {},
    this.progressPeriodKey,
    this.completedPeriods = const [],
    this.lastCompletedKey,
    required this.createdAt,
  });

  String get categoryLabel => switch (category) {
        SmartGoalCategory.memorize => 'حفظ',
        SmartGoalCategory.review => 'مراجعة',
        SmartGoalCategory.read => 'قراءة',
      };

  String get frequencyLabel => switch (frequency) {
        SmartGoalFrequency.daily =>
          intervalCount == 1 ? 'يومياً' : 'كل $intervalCount أيام',
        SmartGoalFrequency.friday =>
          intervalCount == 1 ? 'كل جمعة' : 'كل $intervalCount جمعات',
        SmartGoalFrequency.weekly =>
          intervalCount == 1 ? 'أسبوعياً' : 'كل $intervalCount أسابيع',
      };

  /// Human-readable Arabic summary shown under the goal title on GoalDetailScreen.
  String descriptionSummary({String? surahName}) {
    final verb = switch (category) {
      SmartGoalCategory.memorize => 'أحفظ',
      SmartGoalCategory.review => 'أراجع',
      SmartGoalCategory.read => 'أتلو',
    };
    final scope = switch (rangeMode) {
      GoalRangeMode.quran => 'كل شيء من القرآن الكريم',
      GoalRangeMode.juz => 'الجزء ${targetJuz ?? ''}',
      GoalRangeMode.surah => surahName ?? 'سورة محددة',
      GoalRangeMode.ayahRange =>
        '${surahName ?? 'سورة'} (آية ${startAyah ?? 1} - ${endAyah ?? targetAyahCount})',
      GoalRangeMode.pageRange =>
        'الصفحات من ${startPage ?? 1} إلى ${endPage ?? 604}',
    };
    return '$verb $scope $frequencyLabel';
  }

  bool get hasAyahRange =>
      targetSurahId != null && startAyah != null && endAyah != null;

  bool get hasPageRange => startPage != null && endPage != null;

  String? get rangeLabel {
    if (hasAyahRange) return 'من آية $startAyah إلى $endAyah';
    if (hasPageRange) return 'صفحة $startPage – $endPage';
    return null;
  }

  /// Checks whether [surahId]:[ayahNumber] (and optional [ayahPage]) falls inside this goal's range.
  bool matchesAyahInRange(int surahId, int ayahNumber, {int? ayahPage}) {
    if (hasPageRange && ayahPage != null) {
      return ayahPage >= startPage! && ayahPage <= endPage!;
    }
    if (targetSurahId == null || targetSurahId != surahId || targetJuz != null) {
      return false;
    }
    if (startAyah != null && ayahNumber < startAyah!) return false;
    if (endAyah != null && ayahNumber > endAyah!) return false;
    return true;
  }

  /// Returns the last stopped surah/ayah for the current period, falling back
  /// to the highest ayah in [completedAyahKeys] for legacy saved goals.
  ({int surahId, int ayahNumber})? resumePosition(DateTime now) {
    final key = currentPeriodKey(now);
    if (progressPeriodKey != key) return null;
    if (lastSurahId != null && lastAyahNumber != null && lastAyahNumber! > 0) {
      return (surahId: lastSurahId!, ayahNumber: lastAyahNumber!);
    }
    int? bestSurah;
    var bestAyah = 0;
    for (final k in completedAyahKeys) {
      final parts = k.split(':');
      if (parts.length != 2) continue;
      final sId = int.tryParse(parts[0]);
      final aNum = int.tryParse(parts[1]);
      if (sId == null || aNum == null || aNum <= 0) continue;
      if (targetSurahId != null && sId != targetSurahId) continue;
      if (aNum > bestAyah) {
        bestAyah = aNum;
        bestSurah = sId;
      }
    }
    if (bestSurah != null && bestAyah > 0) {
      return (surahId: bestSurah, ayahNumber: bestAyah);
    }
    return null;
  }

  bool isCompletedForPeriod(DateTime now) {
    final key = currentPeriodKey(now);
    return lastCompletedKey == key || completedPeriods.contains(key);
  }

  static String periodKeyFor(SmartGoalFrequency freq, DateTime now) {
    if (freq == SmartGoalFrequency.daily) {
      return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    }
    // Week-based key (ISO-like week start Monday)
    final monday = now.subtract(Duration(days: now.weekday - 1));
    return 'w-${monday.year}-${monday.month.toString().padLeft(2, '0')}-${monday.day.toString().padLeft(2, '0')}';
  }

  String currentPeriodKey(DateTime now) => periodKeyFor(frequency, now);

  int currentProgressCount(DateTime now) {
    if (isCompletedForPeriod(now)) return targetAyahCount;
    final key = currentPeriodKey(now);
    if (progressPeriodKey != key) return 0;
    return completedAyahKeys.length.clamp(0, targetAyahCount);
  }

  double progressRatio(DateTime now) {
    if (targetAyahCount <= 0) {
      return isCompletedForPeriod(now) ? 1.0 : 0.0;
    }
    return (currentProgressCount(now) / targetAyahCount).clamp(0.0, 1.0);
  }

  int streakCount(DateTime now) {
    if (completedPeriods.isEmpty && lastCompletedKey == null) return 0;
    final set = {...completedPeriods};
    if (lastCompletedKey != null) set.add(lastCompletedKey!);

    final stepDays = frequency == SmartGoalFrequency.daily ? 1 : 7;
    var cursor = now;
    if (!set.contains(periodKeyFor(frequency, cursor))) {
      cursor = cursor.subtract(Duration(days: stepDays));
      if (!set.contains(periodKeyFor(frequency, cursor))) {
        return 0;
      }
    }
    var count = 0;
    while (set.contains(periodKeyFor(frequency, cursor))) {
      count++;
      cursor = cursor.subtract(Duration(days: stepDays));
      if (count > 365) break;
    }
    return count;
  }

  SmartGoal recordAyahProgress(DateTime now, String ayahKey) {
    final periodKey = currentPeriodKey(now);
    final baseKeys =
        progressPeriodKey == periodKey ? {...completedAyahKeys} : <String>{};
    baseKeys.add(ayahKey);
    final reachedTarget =
        targetAyahCount > 0 && baseKeys.length >= targetAyahCount;
    final updatedPeriods = [...completedPeriods];
    if (reachedTarget && !updatedPeriods.contains(periodKey)) {
      updatedPeriods.add(periodKey);
    }

    int? parsedSurah;
    int? parsedAyah;
    final parts = ayahKey.split(':');
    if (parts.length == 2) {
      parsedSurah = int.tryParse(parts[0]);
      parsedAyah = int.tryParse(parts[1]);
    }

    return copyWith(
      completedAyahKeys: baseKeys,
      progressPeriodKey: periodKey,
      completedPeriods: updatedPeriods,
      lastSurahId: parsedSurah,
      lastAyahNumber: parsedAyah,
      lastCompletedKey: reachedTarget ? periodKey : lastCompletedKey,
    );
  }

  SmartGoal toggleCompletion(DateTime now) {
    final periodKey = currentPeriodKey(now);
    final done = isCompletedForPeriod(now);
    final updatedPeriods = [...completedPeriods];
    if (done) {
      updatedPeriods.remove(periodKey);
      return copyWith(
        clearCompleted: true,
        completedPeriods: updatedPeriods,
      );
    } else {
      if (!updatedPeriods.contains(periodKey)) {
        updatedPeriods.add(periodKey);
      }
      return copyWith(
        lastCompletedKey: periodKey,
        completedPeriods: updatedPeriods,
      );
    }
  }

  SmartGoal copyWith({
    String? title,
    SmartGoalCategory? category,
    SmartGoalFrequency? frequency,
    int? targetSurahId,
    int? targetJuz,
    int? targetAyahCount,
    String? lastCompletedKey,
    bool clearCompleted = false,
    Set<String>? completedAyahKeys,
    Set<int>? manuallyCompletedSessions,
    String? progressPeriodKey,
    List<String>? completedPeriods,
    int? lastSurahId,
    int? lastAyahNumber,
    int? startAyah,
    int? endAyah,
    int? startPage,
    int? endPage,
    int? portionAmount,
    GoalPortionUnit? portionUnit,
    GoalRangeMode? rangeMode,
    int? intervalCount,
    DateTime? startDate,
    bool? reverseOrder,
    int? reminderHour,
    int? reminderMinute,
  }) {
    return SmartGoal(
      id: id,
      title: title ?? this.title,
      category: category ?? this.category,
      frequency: frequency ?? this.frequency,
      targetSurahId: targetSurahId ?? this.targetSurahId,
      targetJuz: targetJuz ?? this.targetJuz,
      startAyah: startAyah ?? this.startAyah,
      endAyah: endAyah ?? this.endAyah,
      startPage: startPage ?? this.startPage,
      endPage: endPage ?? this.endPage,
      portionAmount: portionAmount ?? this.portionAmount,
      portionUnit: portionUnit ?? this.portionUnit,
      rangeMode: rangeMode ?? this.rangeMode,
      intervalCount: intervalCount ?? this.intervalCount,
      startDate: startDate ?? this.startDate,
      reverseOrder: reverseOrder ?? this.reverseOrder,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
      lastSurahId: lastSurahId ?? this.lastSurahId,
      lastAyahNumber: lastAyahNumber ?? this.lastAyahNumber,
      targetAyahCount: targetAyahCount ?? this.targetAyahCount,
      completedAyahKeys: completedAyahKeys ?? this.completedAyahKeys,
      manuallyCompletedSessions:
          manuallyCompletedSessions ?? this.manuallyCompletedSessions,
      progressPeriodKey: progressPeriodKey ?? this.progressPeriodKey,
      completedPeriods: completedPeriods ?? this.completedPeriods,
      lastCompletedKey:
          clearCompleted ? null : (lastCompletedKey ?? this.lastCompletedKey),
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category.name,
        'frequency': frequency.name,
        'targetSurahId': targetSurahId,
        'targetJuz': targetJuz,
        'startAyah': startAyah,
        'endAyah': endAyah,
        'startPage': startPage,
        'endPage': endPage,
        'portionAmount': portionAmount,
        'portionUnit': portionUnit.name,
        'rangeMode': rangeMode.name,
        'intervalCount': intervalCount,
        'startDate': startDate?.toIso8601String(),
        'reverseOrder': reverseOrder,
        'reminderHour': reminderHour,
        'reminderMinute': reminderMinute,
        'lastSurahId': lastSurahId,
        'lastAyahNumber': lastAyahNumber,
        'targetAyahCount': targetAyahCount,
        'completedAyahKeys': completedAyahKeys.toList(),
        'manuallyCompletedSessions': manuallyCompletedSessions.toList(),
        'progressPeriodKey': progressPeriodKey,
        'completedPeriods': completedPeriods,
        'lastCompletedKey': lastCompletedKey,
        'createdAt': createdAt.toIso8601String(),
      };

  factory SmartGoal.fromJson(Map<String, dynamic> json) {
    final catName = json['category'] as String? ?? 'read';
    final freqName = json['frequency'] as String? ?? 'daily';
    final portionUnitName = json['portionUnit'] as String?;
    final rangeModeName = json['rangeMode'] as String?;
    final keysRaw = (json['completedAyahKeys'] as List<dynamic>?) ?? const [];
    final manualRaw =
        (json['manuallyCompletedSessions'] as List<dynamic>?) ?? const [];
    final periodsRaw =
        (json['completedPeriods'] as List<dynamic>?) ?? const [];
    final tSurah = json['targetSurahId'] as int?;
    final tJuz = json['targetJuz'] as int?;
    final sAyah = (json['startAyah'] as num?)?.toInt();
    final eAyah = (json['endAyah'] as num?)?.toInt();
    final sPage = (json['startPage'] as num?)?.toInt();
    final ePage = (json['endPage'] as num?)?.toInt();

    GoalRangeMode inferredMode;
    if (rangeModeName != null) {
      inferredMode = GoalRangeMode.values.firstWhere(
        (e) => e.name == rangeModeName,
        orElse: () => GoalRangeMode.quran,
      );
    } else if (sPage != null && ePage != null) {
      inferredMode = GoalRangeMode.pageRange;
    } else if (tJuz != null) {
      inferredMode = GoalRangeMode.juz;
    } else if (tSurah != null && sAyah != null && eAyah != null) {
      inferredMode = GoalRangeMode.ayahRange;
    } else if (tSurah != null) {
      inferredMode = GoalRangeMode.surah;
    } else {
      inferredMode = GoalRangeMode.quran;
    }

    return SmartGoal(
      id: json['id'] as String,
      title: json['title'] as String,
      category: SmartGoalCategory.values.firstWhere(
        (e) => e.name == catName,
        orElse: () => SmartGoalCategory.read,
      ),
      frequency: SmartGoalFrequency.values.firstWhere(
        (e) => e.name == freqName,
        orElse: () => SmartGoalFrequency.daily,
      ),
      targetSurahId: tSurah,
      targetJuz: tJuz,
      startAyah: sAyah,
      endAyah: eAyah,
      startPage: sPage,
      endPage: ePage,
      portionAmount: (json['portionAmount'] as num?)?.toInt() ?? 10,
      portionUnit: GoalPortionUnit.values.firstWhere(
        (e) => e.name == portionUnitName,
        orElse: () => GoalPortionUnit.ayah,
      ),
      rangeMode: inferredMode,
      intervalCount: (json['intervalCount'] as num?)?.toInt() ?? 1,
      startDate: json['startDate'] != null
          ? DateTime.tryParse(json['startDate'] as String)
          : null,
      reverseOrder: json['reverseOrder'] as bool? ?? false,
      reminderHour: (json['reminderHour'] as num?)?.toInt(),
      reminderMinute: (json['reminderMinute'] as num?)?.toInt(),
      lastSurahId: (json['lastSurahId'] as num?)?.toInt(),
      lastAyahNumber: (json['lastAyahNumber'] as num?)?.toInt(),
      targetAyahCount: (json['targetAyahCount'] as num?)?.toInt() ?? 10,
      completedAyahKeys: keysRaw.map((e) => e as String).toSet(),
      manuallyCompletedSessions:
          manualRaw.map((e) => (e as num).toInt()).toSet(),
      progressPeriodKey: json['progressPeriodKey'] as String?,
      completedPeriods: periodsRaw.map((e) => e as String).toList(),
      lastCompletedKey: json['lastCompletedKey'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

class GoalSessionItem {
  final int index;
  final DateTime date;
  final String title;
  final String pageRangeLabel;
  final int startSurahId;
  final int startAyahNumber;
  final int endSurahId;
  final int endAyahNumber;
  final String startAyahSnippet;
  final String endAyahSnippet;
  final List<String> ayahKeys;
  final int completedCount;
  final int totalCount;
  final bool isCompleted;
  final bool isCurrent;

  const GoalSessionItem({
    required this.index,
    required this.date,
    required this.title,
    required this.pageRangeLabel,
    required this.startSurahId,
    required this.startAyahNumber,
    required this.endSurahId,
    required this.endAyahNumber,
    required this.startAyahSnippet,
    required this.endAyahSnippet,
    required this.ayahKeys,
    required this.completedCount,
    required this.totalCount,
    required this.isCompleted,
    required this.isCurrent,
  });

  double get progress {
    if (isCompleted) return 1.0;
    if (totalCount <= 0) return 0.0;
    return (completedCount / totalCount).clamp(0.0, 1.0);
  }

  GoalSessionItem copyWith({
    bool? isCompleted,
    bool? isCurrent,
    int? completedCount,
  }) {
    return GoalSessionItem(
      index: index,
      date: date,
      title: title,
      pageRangeLabel: pageRangeLabel,
      startSurahId: startSurahId,
      startAyahNumber: startAyahNumber,
      endSurahId: endSurahId,
      endAyahNumber: endAyahNumber,
      startAyahSnippet: startAyahSnippet,
      endAyahSnippet: endAyahSnippet,
      ayahKeys: ayahKeys,
      completedCount: completedCount ?? this.completedCount,
      totalCount: totalCount,
      isCompleted: isCompleted ?? this.isCompleted,
      isCurrent: isCurrent ?? this.isCurrent,
    );
  }
}

class RecentReadItem {
  final int surahId;
  final String surahName;
  final int ayahNumber;
  final int page;
  final DateTime readAt;

  const RecentReadItem({
    required this.surahId,
    required this.surahName,
    required this.ayahNumber,
    required this.page,
    required this.readAt,
  });

  Map<String, dynamic> toJson() => {
        'surahId': surahId,
        'surahName': surahName,
        'ayahNumber': ayahNumber,
        'page': page,
        'readAt': readAt.toIso8601String(),
      };

  factory RecentReadItem.fromJson(Map<String, dynamic> json) {
    return RecentReadItem(
      surahId: json['surahId'] as int,
      surahName: json['surahName'] as String,
      ayahNumber: json['ayahNumber'] as int,
      page: json['page'] as int,
      readAt: DateTime.parse(json['readAt'] as String),
    );
  }
}

