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

class SmartGoal {
  final String id;
  final String title;
  final SmartGoalCategory category;
  final SmartGoalFrequency frequency;
  final int? targetSurahId;
  final int? targetJuz;
  final int? startAyah;
  final int? endAyah;
  final int? lastSurahId;
  final int? lastAyahNumber;
  final int targetAyahCount;
  final Set<String> completedAyahKeys;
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
    this.lastSurahId,
    this.lastAyahNumber,
    this.targetAyahCount = 10,
    this.completedAyahKeys = const {},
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
        SmartGoalFrequency.daily => 'يومياً',
        SmartGoalFrequency.friday => 'كل جمعة',
        SmartGoalFrequency.weekly => 'أسبوعياً',
      };

  bool get hasAyahRange =>
      targetSurahId != null && startAyah != null && endAyah != null;

  String? get rangeLabel {
    if (!hasAyahRange) return null;
    return 'من $startAyah إلى $endAyah';
  }

  /// Checks whether [surahId]:[ayahNumber] falls inside this goal's configured ayah range.
  bool matchesAyahInRange(int surahId, int ayahNumber) {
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
    String? lastCompletedKey,
    bool clearCompleted = false,
    Set<String>? completedAyahKeys,
    String? progressPeriodKey,
    List<String>? completedPeriods,
    int? lastSurahId,
    int? lastAyahNumber,
    int? startAyah,
    int? endAyah,
  }) {
    return SmartGoal(
      id: id,
      title: title,
      category: category,
      frequency: frequency,
      targetSurahId: targetSurahId,
      targetJuz: targetJuz,
      startAyah: startAyah ?? this.startAyah,
      endAyah: endAyah ?? this.endAyah,
      lastSurahId: lastSurahId ?? this.lastSurahId,
      lastAyahNumber: lastAyahNumber ?? this.lastAyahNumber,
      targetAyahCount: targetAyahCount,
      completedAyahKeys: completedAyahKeys ?? this.completedAyahKeys,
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
        'lastSurahId': lastSurahId,
        'lastAyahNumber': lastAyahNumber,
        'targetAyahCount': targetAyahCount,
        'completedAyahKeys': completedAyahKeys.toList(),
        'progressPeriodKey': progressPeriodKey,
        'completedPeriods': completedPeriods,
        'lastCompletedKey': lastCompletedKey,
        'createdAt': createdAt.toIso8601String(),
      };

  factory SmartGoal.fromJson(Map<String, dynamic> json) {
    final catName = json['category'] as String? ?? 'read';
    final freqName = json['frequency'] as String? ?? 'daily';
    final keysRaw = (json['completedAyahKeys'] as List<dynamic>?) ?? const [];
    final periodsRaw =
        (json['completedPeriods'] as List<dynamic>?) ?? const [];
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
      targetSurahId: json['targetSurahId'] as int?,
      targetJuz: json['targetJuz'] as int?,
      startAyah: (json['startAyah'] as num?)?.toInt(),
      endAyah: (json['endAyah'] as num?)?.toInt(),
      lastSurahId: (json['lastSurahId'] as num?)?.toInt(),
      lastAyahNumber: (json['lastAyahNumber'] as num?)?.toInt(),
      targetAyahCount: (json['targetAyahCount'] as num?)?.toInt() ?? 10,
      completedAyahKeys: keysRaw.map((e) => e as String).toSet(),
      progressPeriodKey: json['progressPeriodKey'] as String?,
      completedPeriods: periodsRaw.map((e) => e as String).toList(),
      lastCompletedKey: json['lastCompletedKey'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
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

