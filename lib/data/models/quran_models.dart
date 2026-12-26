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

  factory Surah.fromJson(Map<String, dynamic> json) {
    final rawAyahs = (json['ayahs'] as List<dynamic>)
        .map((e) => Ayah.fromJson(e as Map<String, dynamic>))
        .toList();
    return Surah(
      id: json['id'] as int,
      name: json['name'] as String,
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

class BookmarkItem {
  final int surahId;
  final String surahName;
  final int ayahNumber;
  final int page;
  final DateTime createdAt;

  const BookmarkItem({
    required this.surahId,
    required this.surahName,
    required this.ayahNumber,
    required this.page,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'surahId': surahId,
        'surahName': surahName,
        'ayahNumber': ayahNumber,
        'page': page,
        'createdAt': createdAt.toIso8601String(),
      };

  factory BookmarkItem.fromJson(Map<String, dynamic> json) {
    return BookmarkItem(
      surahId: json['surahId'] as int,
      surahName: json['surahName'] as String,
      ayahNumber: json['ayahNumber'] as int,
      page: json['page'] as int,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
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
  final String? lastCompletedKey;
  final DateTime createdAt;

  const SmartGoal({
    required this.id,
    required this.title,
    required this.category,
    required this.frequency,
    this.targetSurahId,
    this.targetJuz,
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

  bool isCompletedForPeriod(DateTime now) {
    if (lastCompletedKey == null) return false;
    return lastCompletedKey == currentPeriodKey(now);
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

  SmartGoal copyWith({String? lastCompletedKey, bool clearCompleted = false}) {
    return SmartGoal(
      id: id,
      title: title,
      category: category,
      frequency: frequency,
      targetSurahId: targetSurahId,
      targetJuz: targetJuz,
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
        'lastCompletedKey': lastCompletedKey,
        'createdAt': createdAt.toIso8601String(),
      };

  factory SmartGoal.fromJson(Map<String, dynamic> json) {
    final catName = json['category'] as String? ?? 'read';
    final freqName = json['frequency'] as String? ?? 'daily';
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
      lastCompletedKey: json['lastCompletedKey'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

