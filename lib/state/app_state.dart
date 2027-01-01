import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quran_ai/core/utils/goal_sessions_helper.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/data/repositories/quran_repository.dart';
import 'package:quran_ai/data/services/app_update_service.dart';
import 'package:quran_ai/data/services/update_background_service.dart';
import 'package:quran_ai/data/services/backup_service.dart';
import 'package:quran_ai/data/services/groq_whisper_service.dart';
import 'package:quran_ai/data/services/notification_service.dart';
import 'package:quran_ai/data/services/tafsir_service.dart';
import 'package:quran_ai/data/services/voice_calibration_service.dart';
import 'package:quran_ai/data/services/whisper_quran_service.dart';

enum MushafDisplayMode {
  cards,
  paperContinuous,
  paperPaged,
}

enum RecitationEngine {
  tarteelWhisper,
  localSpeech,
  groqWhisper,
}

class AppState extends ChangeNotifier {
  final QuranRepository repository;
  final WhisperQuranService whisperService;
  final GroqWhisperService groqService;
  final AppUpdateService updateService;
  final TafsirService tafsirService;
  final NotificationService notificationService;

  bool isInitialized = false;
  bool whisperModelReady = false;
  bool isDownloadingWhisper = false;
  double whisperDownloadProgress = 0.0;
  String? whisperError;

  // Voice Calibration state
  VoiceProfile voiceProfile = const VoiceProfile.defaults();
  bool voiceCalibrationPromptDismissed = false;

  // Tafsir state
  Set<String> downloadedTafsirIds = {};
  String selectedTafsirId = 'ar.muyassar';
  String? downloadingTafsirId;
  double tafsirDownloadProgress = 0.0;
  String? tafsirError;

  // In-App Update state
  String currentAppVersion = '1.0.1+2';
  AppUpdateInfo? availableUpdate;
  bool isCheckingUpdate = false;
  bool isDownloadingUpdate = false;
  double updateDownloadProgress = 0.0;
  int updateReceivedBytes = 0;
  int updateTotalBytes = 0;
  bool get hasPartialUpdateDownload =>
      updateReceivedBytes > 0 &&
      (updateTotalBytes <= 0 || updateReceivedBytes < updateTotalBytes);
  String? updateError;
  String? updateStatusMessage;
  String? dismissedUpdateTag;
  String? downloadedUpdateApkPath;
  bool _backgroundUpdateEnabled = false;
  StreamSubscription<Map<String, dynamic>?>? _bgProgressSub;
  StreamSubscription<Map<String, dynamic>?>? _bgCompletedSub;
  StreamSubscription<Map<String, dynamic>?>? _bgErrorSub;

  // Reading / Wird state (defaults match Al-Baqarah, Ayah 1, Page 2)
  int lastSurahId = 2;
  int lastAyahNumber = 1;
  int lastPage = 2;

  // Progress & Journey stats (all start at 0 for new users)
  int currentStreak = 0;
  int bestStreak = 0;
  int dailyGoalMinutes = 10;
  int todayMinutes = 0;
  int weeklyAyahsCount = 0;
  int totalMinutes = 0;
  int activeDaysCount = 0;
  int correctWordsCount = 0;
  int totalAttemptedWords = 0;

  /// ISO date (yyyy-MM-dd) -> minutes recited
  Map<String, int> dailyActivityMinutes = {};

  /// Week key (w-yyyy-MM-dd) -> accuracy counts
  Map<String, WeeklyAccuracyStats> weeklyAccuracyHistory = {};

  /// Cumulative mistake counts keyed by `surahId:ayahNumber:surahName`
  Map<String, int> mistakeCounts = {};

  // Preferences
  QuranRiwayah riwayah = QuranRiwayah.hafs;
  String selectedReciterId = 'husary';
  double quranFontSize = 25.0;
  MushafDisplayMode mushafDisplayMode = MushafDisplayMode.cards;
  RecitationEngine recitationEngine = RecitationEngine.tarteelWhisper;
  TarteelModelVariant tarteelModelVariant = TarteelModelVariant.tiny;
  String groqApiKey = '';
  ThemeMode themeMode = ThemeMode.system;
  bool tajweedEnabled = false;
  ReminderSettings reminderSettings = const ReminderSettings();

  // Mistakes, Bookmarks, Smart Goals & Recent Reads
  List<MistakeRecord> mistakes = [];
  List<BookmarkItem> bookmarks = [];
  List<SmartGoal> smartGoals = [];
  List<RecentReadItem> recentReads = [];

  AppState({
    required this.repository,
    WhisperQuranService? whisperService,
    GroqWhisperService? groqService,
    AppUpdateService? updateService,
    TafsirService? tafsirService,
    NotificationService? notificationService,
  })  : whisperService = whisperService ?? WhisperQuranService(),
        groqService = groqService ?? GroqWhisperService(),
        updateService = updateService ?? AppUpdateService(),
        tafsirService = tafsirService ?? TafsirService(),
        notificationService = notificationService ?? NotificationService();

  bool get hasAccuracyData => totalAttemptedWords > 0;

  double get accuracyPercent {
    if (totalAttemptedWords == 0) return 0.0;
    return ((correctWordsCount / totalAttemptedWords) * 100).clamp(0.0, 100.0);
  }

  int get wrongWordsCount =>
      mistakes.where((m) => m.type == MistakeType.wrongWord).length;

  int get missedWordsCount =>
      mistakes.where((m) => m.type == MistakeType.missedWord).length;

  int get mistakeAyahsCount {
    return mistakes.map((m) => '${m.surahId}:${m.ayahNumber}').toSet().length;
  }

  List<Reciter> get availableReciters => repository.recitersFor(riwayah);

  Reciter get currentReciter {
    final list = availableReciters;
    if (list.isEmpty) {
      return const Reciter(
        id: 'husary',
        nameAr: 'محمود خليل الحصري',
        nameEn: 'Mahmoud Khalil Al-Husary',
        style: 'مرتل • حفص عن عاصم',
        baseUrl: 'https://everyayah.com/data/Husary_128kbps/',
      );
    }
    return list.firstWhere(
      (r) => r.id == selectedReciterId,
      orElse: () => list.first,
    );
  }

  Surah? get lastSurah => repository.getSurah(lastSurahId);

  Future<void> initialize({bool skipAssetLoad = false}) async {
    if (!skipAssetLoad) {
      await repository.loadAll();
    }

    final prefs = await SharedPreferences.getInstance();
    lastSurahId = prefs.getInt('lastSurahId') ?? 2;
    lastAyahNumber = prefs.getInt('lastAyahNumber') ?? 1;
    lastPage = prefs.getInt('lastPage') ?? 2;

    currentStreak = prefs.getInt('currentStreak') ?? 0;
    bestStreak = prefs.getInt('bestStreak') ?? 0;
    dailyGoalMinutes = prefs.getInt('dailyGoalMinutes') ?? 10;
    todayMinutes = prefs.getInt('todayMinutes') ?? 0;
    weeklyAyahsCount = prefs.getInt('weeklyAyahsCount') ?? 0;
    totalMinutes = prefs.getInt('totalMinutes') ?? 0;
    activeDaysCount = prefs.getInt('activeDaysCount') ?? 0;
    correctWordsCount = prefs.getInt('correctWordsCount') ?? 0;
    totalAttemptedWords = prefs.getInt('totalAttemptedWords') ?? 0;

    final riwayahIdx = prefs.getInt('riwayah') ?? 0;
    riwayah = QuranRiwayah
        .values[riwayahIdx.clamp(0, QuranRiwayah.values.length - 1)];
    if (riwayah == QuranRiwayah.warsh && !skipAssetLoad) {
      await repository.loadWarsh();
    }

    selectedReciterId = prefs.getString('selectedReciterId') ?? 'husary';
    quranFontSize = prefs.getDouble('quranFontSize') ?? 25.0;
    final mushafIdx = prefs.getInt('mushafDisplayMode') ?? 0;
    mushafDisplayMode = MushafDisplayMode
        .values[mushafIdx.clamp(0, MushafDisplayMode.values.length - 1)];

    final engineIdx = prefs.getInt('recitationEngine') ?? 0;
    recitationEngine = RecitationEngine
        .values[engineIdx.clamp(0, RecitationEngine.values.length - 1)];

    final variantIdx = prefs.getInt('tarteelModelVariant') ?? 0;
    tarteelModelVariant = TarteelModelVariant
        .values[variantIdx.clamp(0, TarteelModelVariant.values.length - 1)];
    groqApiKey = prefs.getString('groqApiKey') ?? '';
    final themeIdx = prefs.getInt('themeMode') ?? ThemeMode.system.index;
    themeMode = ThemeMode.values[themeIdx.clamp(0, ThemeMode.values.length - 1)];
    tajweedEnabled = prefs.getBool('tajweedEnabled') ?? false;

    final reminderStr = prefs.getString('reminderSettings');
    if (reminderStr != null) {
      try {
        reminderSettings = ReminderSettings.fromJson(
          jsonDecode(reminderStr) as Map<String, dynamic>,
        );
      } catch (_) {
        reminderSettings = const ReminderSettings();
      }
    }

    final activityStr = prefs.getString('dailyActivityMinutes');
    if (activityStr != null) {
      final decoded = jsonDecode(activityStr) as Map<String, dynamic>;
      dailyActivityMinutes =
          decoded.map((k, v) => MapEntry(k, (v as num).toInt()));
      // Keep todayMinutes accurate when calendar day rolls over
      todayMinutes = dailyActivityMinutes[_dateKey(DateTime.now())] ?? 0;
    } else {
      dailyActivityMinutes = {};
    }

    final accuracyStr = prefs.getString('weeklyAccuracyHistory');
    if (accuracyStr != null) {
      try {
        final decoded = jsonDecode(accuracyStr) as Map<String, dynamic>;
        weeklyAccuracyHistory = decoded.map(
          (k, v) => MapEntry(
            k,
            WeeklyAccuracyStats.fromJson(v as Map<String, dynamic>),
          ),
        );
      } catch (_) {
        weeklyAccuracyHistory = {};
      }
    }

    final mistakeCountsStr = prefs.getString('mistakeCounts');
    if (mistakeCountsStr != null) {
      try {
        final decoded = jsonDecode(mistakeCountsStr) as Map<String, dynamic>;
        mistakeCounts = decoded.map((k, v) => MapEntry(k, (v as num).toInt()));
      } catch (_) {
        mistakeCounts = {};
      }
    }

    final mistakesStr = prefs.getString('mistakes');
    if (mistakesStr != null) {
      final list = jsonDecode(mistakesStr) as List<dynamic>;
      mistakes = list
          .map((e) => MistakeRecord.fromJson(e as Map<String, dynamic>))
          .toList();
    }

    final bookmarksStr = prefs.getString('bookmarks');
    if (bookmarksStr != null) {
      final list = jsonDecode(bookmarksStr) as List<dynamic>;
      bookmarks = list
          .map((e) => BookmarkItem.fromJson(e as Map<String, dynamic>))
          .toList();
    }

    final goalsStr = prefs.getString('smartGoals');
    if (goalsStr != null) {
      final list = jsonDecode(goalsStr) as List<dynamic>;
      smartGoals = list
          .map((e) => SmartGoal.fromJson(e as Map<String, dynamic>))
          .toList();
    } else {
      smartGoals = [
        SmartGoal(
          id: 'default-kahf',
          title: 'سورة الكهف كل جمعة',
          category: SmartGoalCategory.read,
          frequency: SmartGoalFrequency.friday,
          rangeMode: GoalRangeMode.surah,
          portionUnit: GoalPortionUnit.surah,
          portionAmount: 1,
          targetSurahId: 18,
          targetAyahCount: 110,
          startDate: GoalSessionsHelper.alignStartDateForFrequency(
            DateTime.now(),
            SmartGoalFrequency.friday,
          ),
          createdAt: DateTime.now(),
        ),
        SmartGoal(
          id: 'default-juz30',
          title: 'مراجعة الجزء 30',
          category: SmartGoalCategory.review,
          frequency: SmartGoalFrequency.weekly,
          targetSurahId: 78,
          targetJuz: 30,
          targetAyahCount: 564,
          createdAt: DateTime.now(),
        ),
      ];
    }

    final recentStr = prefs.getString('recentReads');
    if (recentStr != null) {
      final list = jsonDecode(recentStr) as List<dynamic>;
      recentReads = list
          .map((e) => RecentReadItem.fromJson(e as Map<String, dynamic>))
          .take(5)
          .toList();
    } else {
      recentReads = [
        RecentReadItem(
          surahId: lastSurahId,
          surahName: lastSurah?.name ?? 'سورة البقرة',
          ayahNumber: lastAyahNumber,
          page: lastPage,
          readAt: DateTime.now(),
        ),
      ];
    }

    dismissedUpdateTag = prefs.getString('dismissedUpdateTag');
    selectedTafsirId = prefs.getString('selectedTafsirId') ?? 'ar.muyassar';
    voiceCalibrationPromptDismissed =
        prefs.getBool('voiceCalibrationPromptDismissed') ?? false;
    final voiceStr = prefs.getString('voiceProfile');
    if (voiceStr != null) {
      try {
        voiceProfile = VoiceProfile.fromJson(
          jsonDecode(voiceStr) as Map<String, dynamic>,
        );
      } catch (_) {
        voiceProfile = const VoiceProfile.defaults();
      }
    }

    if (!skipAssetLoad) {
      whisperModelReady =
          await whisperService.isModelDownloaded(variant: tarteelModelVariant);
      downloadedTafsirIds = await tafsirService.listDownloadedIds();
      if (downloadedTafsirIds.isNotEmpty &&
          !downloadedTafsirIds.contains(selectedTafsirId)) {
        selectedTafsirId = downloadedTafsirIds.first;
      }
      currentAppVersion = await updateService.getCurrentVersionLabel();
      _attachBackgroundUpdateListeners();
      unawaited(checkForUpdates(silent: true));
      unawaited(syncReminders());
    }
    isInitialized = true;
    notifyListeners();
  }

  Future<void> setTarteelModelVariant(TarteelModelVariant variant) async {
    tarteelModelVariant = variant;
    whisperError = null;
    whisperModelReady =
        await whisperService.isModelDownloaded(variant: variant);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('tarteelModelVariant', variant.index);
  }

  Future<void> setGroqApiKey(String key) async {
    groqApiKey = key.trim();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('groqApiKey', groqApiKey);
  }

  Future<void> downloadWhisperModel() async {
    if (isDownloadingWhisper) return;
    isDownloadingWhisper = true;
    whisperDownloadProgress = 0.0;
    whisperError = null;
    notifyListeners();

    try {
      await whisperService.downloadModel(
        variant: tarteelModelVariant,
        onProgress: (p) {
          whisperDownloadProgress = p;
          notifyListeners();
        },
      );
      whisperModelReady = true;
    } catch (e) {
      whisperError = 'تعذّر تحميل النموذج: $e';
    } finally {
      isDownloadingWhisper = false;
      notifyListeners();
    }
  }

  Future<void> deleteWhisperModel() async {
    await whisperService.deleteModel(variant: tarteelModelVariant);
    whisperModelReady = false;
    whisperDownloadProgress = 0.0;
    notifyListeners();
  }

  String _dateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> updateLastRead({
    required int surahId,
    required int ayahNumber,
    required int page,
  }) async {
    lastSurahId = surahId;
    lastAyahNumber = ayahNumber;
    lastPage = page;

    final goalsChanged = _applyGoalProgress(
      surahId: surahId,
      ayahNumber: ayahNumber,
    );
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('lastSurahId', surahId);
    await prefs.setInt('lastAyahNumber', ayahNumber);
    await prefs.setInt('lastPage', page);
    if (goalsChanged) {
      await _persistSmartGoals();
    }
  }

  /// Saves the stopped-at ayah to the 5-item [recentReads] history (called on exit).
  Future<void> commitRecentRead({
    required int surahId,
    required int ayahNumber,
    required int page,
  }) async {
    final surahName =
        repository.getSurah(surahId)?.name ?? 'سورة $surahId';
    recentReads.removeWhere(
      (r) => r.surahId == surahId && r.ayahNumber == ayahNumber,
    );
    recentReads.insert(
      0,
      RecentReadItem(
        surahId: surahId,
        surahName: surahName,
        ayahNumber: ayahNumber,
        page: page,
        readAt: DateTime.now(),
      ),
    );
    if (recentReads.length > 5) {
      recentReads = recentReads.sublist(0, 5);
    }

    final goalsChanged = _applyGoalProgress(
      surahId: surahId,
      ayahNumber: ayahNumber,
    );

    Future.microtask(notifyListeners);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'recentReads',
      jsonEncode(recentReads.map((e) => e.toJson()).toList()),
    );
    if (goalsChanged) {
      await _persistSmartGoals();
    }
  }

  Future<void> recordRecitationSession({
    required int correctWords,
    required int totalWords,
    required List<MistakeRecord> newMistakes,
    int ayahsCompleted = 1,
    int minutesSpent = 1,
  }) async {
    correctWordsCount += correctWords;
    totalAttemptedWords += totalWords;
    weeklyAyahsCount += ayahsCompleted;
    todayMinutes += minutesSpent;
    totalMinutes += minutesSpent;

    final now = DateTime.now();
    final todayKey = _dateKey(now);
    final hadToday = dailyActivityMinutes.containsKey(todayKey) &&
        (dailyActivityMinutes[todayKey] ?? 0) > 0;
    dailyActivityMinutes[todayKey] =
        (dailyActivityMinutes[todayKey] ?? 0) + minutesSpent;
    if (!hadToday) {
      activeDaysCount += 1;
      currentStreak += 1;
      if (currentStreak > bestStreak) {
        bestStreak = currentStreak;
      }
    }

    if (totalWords > 0) {
      final weekKey = SmartGoal.periodKeyFor(SmartGoalFrequency.weekly, now);
      final prev = weeklyAccuracyHistory[weekKey] ??
          const WeeklyAccuracyStats(correctWords: 0, totalWords: 0);
      weeklyAccuracyHistory[weekKey] = WeeklyAccuracyStats(
        correctWords: prev.correctWords + correctWords,
        totalWords: prev.totalWords + totalWords,
      );
    }

    for (final m in newMistakes) {
      final exists = mistakes.any((existing) =>
          existing.surahId == m.surahId &&
          existing.ayahNumber == m.ayahNumber &&
          existing.expectedWord == m.expectedWord &&
          existing.type == m.type);
      if (!exists) {
        mistakes.insert(0, m);
      }
      final countKey = '${m.surahId}:${m.ayahNumber}:${m.surahName}';
      mistakeCounts[countKey] = (mistakeCounts[countKey] ?? 0) + 1;
    }

    notifyListeners();
    await _persistStats();
    unawaited(syncReminders());
  }

  /// Returns top surahs ranked by cumulative mistake count.
  List<SurahMistakeSummary> get topMistakeSurahs {
    final bySurah = <int, int>{};
    final names = <int, String>{};
    final ayahCounts = <int, Map<int, int>>{};

    void addEntry(int surahId, String surahName, int ayahNumber, int count) {
      bySurah[surahId] = (bySurah[surahId] ?? 0) + count;
      names[surahId] = surahName;
      final map = ayahCounts.putIfAbsent(surahId, () => {});
      map[ayahNumber] = (map[ayahNumber] ?? 0) + count;
    }

    if (mistakeCounts.isNotEmpty) {
      for (final entry in mistakeCounts.entries) {
        final parts = entry.key.split(':');
        if (parts.length < 3) continue;
        final surahId = int.tryParse(parts[0]);
        final ayahNum = int.tryParse(parts[1]);
        final surahName = parts.sublist(2).join(':');
        if (surahId == null || ayahNum == null) continue;
        addEntry(surahId, surahName, ayahNum, entry.value);
      }
    } else {
      for (final m in mistakes) {
        addEntry(m.surahId, m.surahName, m.ayahNumber, 1);
      }
    }

    final list = bySurah.entries.map((entry) {
      final ayahs = ayahCounts[entry.key];
      int? topAyah;
      var maxCount = -1;
      if (ayahs != null) {
        for (final a in ayahs.entries) {
          if (a.value > maxCount) {
            maxCount = a.value;
            topAyah = a.key;
          }
        }
      }
      return SurahMistakeSummary(
        surahId: entry.key,
        surahName: names[entry.key] ?? 'سورة ${entry.key}',
        count: entry.value,
        topAyahNumber: topAyah,
      );
    }).toList();
    list.sort((a, b) => b.count.compareTo(a.count));
    return list.take(5).toList();
  }

  Future<void> resolveMistake(String id) async {
    mistakes.removeWhere((m) => m.id == id);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'mistakes',
      jsonEncode(mistakes.map((m) => m.toJson()).toList()),
    );
    unawaited(syncReminders());
  }

  BookmarkItem? getBookmark(int surahId, int ayahNumber) {
    for (final b in bookmarks) {
      if (b.surahId == surahId && b.ayahNumber == ayahNumber) return b;
    }
    return null;
  }

  Future<void> saveBookmark({
    required Surah surah,
    required Ayah ayah,
    required BookmarkCategory category,
    String? note,
  }) async {
    final trimmedNote = note?.trim();
    final normalizedNote =
        (trimmedNote == null || trimmedNote.isEmpty) ? null : trimmedNote;
    final existingIdx = bookmarks.indexWhere(
      (b) => b.surahId == surah.id && b.ayahNumber == ayah.numberInSurah,
    );
    if (existingIdx >= 0) {
      bookmarks[existingIdx] = bookmarks[existingIdx].copyWith(
        category: category,
        note: normalizedNote,
        clearNote: normalizedNote == null,
      );
    } else {
      bookmarks.insert(
        0,
        BookmarkItem(
          surahId: surah.id,
          surahName: surah.name,
          ayahNumber: ayah.numberInSurah,
          page: ayah.page,
          category: category,
          note: normalizedNote,
          createdAt: DateTime.now(),
        ),
      );
    }
    notifyListeners();
    await _persistBookmarks();
  }

  Future<void> removeBookmark(int surahId, int ayahNumber) async {
    bookmarks.removeWhere(
      (b) => b.surahId == surahId && b.ayahNumber == ayahNumber,
    );
    notifyListeners();
    await _persistBookmarks();
  }

  Future<void> toggleBookmark({
    required Surah surah,
    required Ayah ayah,
  }) async {
    final existingIdx = bookmarks.indexWhere(
      (b) => b.surahId == surah.id && b.ayahNumber == ayah.numberInSurah,
    );
    if (existingIdx >= 0) {
      bookmarks.removeAt(existingIdx);
    } else {
      bookmarks.insert(
        0,
        BookmarkItem(
          surahId: surah.id,
          surahName: surah.name,
          ayahNumber: ayah.numberInSurah,
          page: ayah.page,
          createdAt: DateTime.now(),
        ),
      );
    }
    notifyListeners();
    await _persistBookmarks();
  }

  Future<void> _persistBookmarks() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'bookmarks',
      jsonEncode(bookmarks.map((b) => b.toJson()).toList()),
    );
  }

  bool isBookmarked(int surahId, int ayahNumber) {
    return bookmarks.any(
      (b) => b.surahId == surahId && b.ayahNumber == ayahNumber,
    );
  }

  Future<void> setReciter(String reciterId) async {
    selectedReciterId = reciterId;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('selectedReciterId', reciterId);
  }

  Future<void> setMushafDisplayMode(MushafDisplayMode mode) async {
    mushafDisplayMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('mushafDisplayMode', mode.index);
  }

  Future<void> setRecitationEngine(RecitationEngine engine) async {
    recitationEngine = engine;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('recitationEngine', engine.index);
  }

  Future<void> setRiwayah(
    QuranRiwayah newRiwayah, {
    bool skipAssetLoad = false,
  }) async {
    if (riwayah == newRiwayah &&
        (newRiwayah != QuranRiwayah.warsh || repository.isWarshLoaded)) {
      return;
    }
    riwayah = newRiwayah;
    if (newRiwayah == QuranRiwayah.warsh && !skipAssetLoad) {
      await repository.loadWarsh();
    }
    final reciters = availableReciters;
    if (reciters.isNotEmpty &&
        !reciters.any((r) => r.id == selectedReciterId)) {
      selectedReciterId = reciters.first.id;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('selectedReciterId', selectedReciterId);
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('riwayah', newRiwayah.index);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('themeMode', mode.index);
  }

  Future<void> setTajweedEnabled(bool enabled) async {
    tajweedEnabled = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('tajweedEnabled', enabled);
  }

  Future<void> updateReminderSettings(
    ReminderSettings newSettings, {
    bool requestPermissionIfEnabling = true,
  }) async {
    final enablingAny = (!reminderSettings.dailyEnabled &&
            newSettings.dailyEnabled) ||
        (!reminderSettings.fridayKahfEnabled &&
            newSettings.fridayKahfEnabled) ||
        (!reminderSettings.weeklyReviewEnabled &&
            newSettings.weeklyReviewEnabled);
    if (requestPermissionIfEnabling && enablingAny) {
      await notificationService.requestPermissions();
    }
    reminderSettings = newSettings;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'reminderSettings',
      jsonEncode(reminderSettings.toJson()),
    );
    await syncReminders();
  }

  Future<void> sendTestNotification() async {
    await notificationService.requestPermissions();
    await notificationService.showTestNotification();
  }

  Future<void> syncReminders() async {
    final hasKahfGoal = smartGoals.any(
      (g) => g.targetSurahId == 18 && g.frequency == SmartGoalFrequency.friday,
    );
    await notificationService.syncGoalReminders(
      settings: reminderSettings,
      dailyGoalMetToday:
          dailyGoalMinutes > 0 && todayMinutes >= dailyGoalMinutes,
      currentStreak: currentStreak,
      mistakesCount: mistakes.length,
      hasKahfGoal: hasKahfGoal,
    );
  }

  /// Exports all user progress, bookmarks, goals, mistakes, and preferences as JSON.
  String exportBackupJson() {
    final data = <String, dynamic>{
      'lastSurahId': lastSurahId,
      'lastAyahNumber': lastAyahNumber,
      'lastPage': lastPage,
      'currentStreak': currentStreak,
      'bestStreak': bestStreak,
      'dailyGoalMinutes': dailyGoalMinutes,
      'todayMinutes': todayMinutes,
      'weeklyAyahsCount': weeklyAyahsCount,
      'totalMinutes': totalMinutes,
      'activeDaysCount': activeDaysCount,
      'correctWordsCount': correctWordsCount,
      'totalAttemptedWords': totalAttemptedWords,
      'dailyActivityMinutes': dailyActivityMinutes,
      'weeklyAccuracyHistory': weeklyAccuracyHistory.map(
        (k, v) => MapEntry(k, v.toJson()),
      ),
      'mistakeCounts': mistakeCounts,
      'riwayah': riwayah.index,
      'selectedReciterId': selectedReciterId,
      'quranFontSize': quranFontSize,
      'mushafDisplayMode': mushafDisplayMode.index,
      'recitationEngine': recitationEngine.index,
      'tarteelModelVariant': tarteelModelVariant.index,
      'themeMode': themeMode.index,
      'tajweedEnabled': tajweedEnabled,
      'selectedTafsirId': selectedTafsirId,
      'reminderSettings': reminderSettings.toJson(),
      'mistakes': mistakes.map((m) => m.toJson()).toList(),
      'bookmarks': bookmarks.map((b) => b.toJson()).toList(),
      'smartGoals': smartGoals.map((g) => g.toJson()).toList(),
      'recentReads': recentReads.map((r) => r.toJson()).toList(),
    };
    return BackupService.encodeBackup(data);
  }

  /// Restores state and SharedPreferences from a validated JSON backup.
  Future<BackupPreview> importBackupJson(
    String rawJson, {
    bool syncNotifications = true,
  }) async {
    final preview = BackupService.parseAndValidate(rawJson);
    final data = preview.data;

    lastSurahId = (data['lastSurahId'] as num?)?.toInt() ?? lastSurahId;
    lastAyahNumber =
        (data['lastAyahNumber'] as num?)?.toInt() ?? lastAyahNumber;
    lastPage = (data['lastPage'] as num?)?.toInt() ?? lastPage;

    currentStreak = (data['currentStreak'] as num?)?.toInt() ?? 0;
    bestStreak = (data['bestStreak'] as num?)?.toInt() ?? 0;
    dailyGoalMinutes = (data['dailyGoalMinutes'] as num?)?.toInt() ?? 10;
    weeklyAyahsCount = (data['weeklyAyahsCount'] as num?)?.toInt() ?? 0;
    totalMinutes = (data['totalMinutes'] as num?)?.toInt() ?? 0;
    activeDaysCount = (data['activeDaysCount'] as num?)?.toInt() ?? 0;
    correctWordsCount = (data['correctWordsCount'] as num?)?.toInt() ?? 0;
    totalAttemptedWords = (data['totalAttemptedWords'] as num?)?.toInt() ?? 0;

    final activityRaw = data['dailyActivityMinutes'];
    if (activityRaw is Map) {
      dailyActivityMinutes = activityRaw.map(
        (k, v) => MapEntry(k.toString(), (v as num).toInt()),
      );
    } else {
      dailyActivityMinutes = {};
    }
    todayMinutes = dailyActivityMinutes[_dateKey(DateTime.now())] ?? 0;

    final accuracyRaw = data['weeklyAccuracyHistory'];
    if (accuracyRaw is Map) {
      weeklyAccuracyHistory = accuracyRaw.map(
        (k, v) => MapEntry(
          k.toString(),
          WeeklyAccuracyStats.fromJson(v as Map<String, dynamic>),
        ),
      );
    } else {
      weeklyAccuracyHistory = {};
    }

    final mistakeCountsRaw = data['mistakeCounts'];
    if (mistakeCountsRaw is Map) {
      mistakeCounts = mistakeCountsRaw.map(
        (k, v) => MapEntry(k.toString(), (v as num).toInt()),
      );
    } else {
      mistakeCounts = {};
    }

    final riwayahIdx = (data['riwayah'] as num?)?.toInt() ?? riwayah.index;
    riwayah = QuranRiwayah
        .values[riwayahIdx.clamp(0, QuranRiwayah.values.length - 1)];
    selectedReciterId =
        data['selectedReciterId'] as String? ?? selectedReciterId;
    quranFontSize =
        (data['quranFontSize'] as num?)?.toDouble() ?? quranFontSize;
    final mushafIdx =
        (data['mushafDisplayMode'] as num?)?.toInt() ?? mushafDisplayMode.index;
    mushafDisplayMode = MushafDisplayMode
        .values[mushafIdx.clamp(0, MushafDisplayMode.values.length - 1)];
    final engineIdx =
        (data['recitationEngine'] as num?)?.toInt() ?? recitationEngine.index;
    recitationEngine = RecitationEngine
        .values[engineIdx.clamp(0, RecitationEngine.values.length - 1)];
    final variantIdx = (data['tarteelModelVariant'] as num?)?.toInt() ??
        tarteelModelVariant.index;
    tarteelModelVariant = TarteelModelVariant
        .values[variantIdx.clamp(0, TarteelModelVariant.values.length - 1)];
    final themeIdx = (data['themeMode'] as num?)?.toInt() ?? themeMode.index;
    themeMode = ThemeMode.values[themeIdx.clamp(0, ThemeMode.values.length - 1)];
    tajweedEnabled = data['tajweedEnabled'] as bool? ?? tajweedEnabled;
    selectedTafsirId = data['selectedTafsirId'] as String? ?? selectedTafsirId;

    final reminderRaw = data['reminderSettings'];
    if (reminderRaw is Map<String, dynamic>) {
      reminderSettings = ReminderSettings.fromJson(reminderRaw);
    }

    final mistakesRaw = data['mistakes'];
    if (mistakesRaw is List) {
      mistakes = mistakesRaw
          .map((e) => MistakeRecord.fromJson(e as Map<String, dynamic>))
          .toList();
    }

    final bookmarksRaw = data['bookmarks'];
    if (bookmarksRaw is List) {
      bookmarks = bookmarksRaw
          .map((e) => BookmarkItem.fromJson(e as Map<String, dynamic>))
          .toList();
    }

    final goalsRaw = data['smartGoals'];
    if (goalsRaw is List) {
      smartGoals = goalsRaw
          .map((e) => SmartGoal.fromJson(e as Map<String, dynamic>))
          .toList();
    }

    final recentRaw = data['recentReads'];
    if (recentRaw is List) {
      recentReads = recentRaw
          .map((e) => RecentReadItem.fromJson(e as Map<String, dynamic>))
          .take(5)
          .toList();
    }

    // Persist everything cleanly
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('lastSurahId', lastSurahId);
    await prefs.setInt('lastAyahNumber', lastAyahNumber);
    await prefs.setInt('lastPage', lastPage);
    await prefs.setInt('dailyGoalMinutes', dailyGoalMinutes);
    await prefs.setDouble('quranFontSize', quranFontSize);
    await prefs.setInt('riwayah', riwayah.index);
    await prefs.setString('selectedReciterId', selectedReciterId);
    await prefs.setInt('mushafDisplayMode', mushafDisplayMode.index);
    await prefs.setInt('recitationEngine', recitationEngine.index);
    await prefs.setInt('tarteelModelVariant', tarteelModelVariant.index);
    await prefs.setInt('themeMode', themeMode.index);
    await prefs.setBool('tajweedEnabled', tajweedEnabled);
    await prefs.setString('selectedTafsirId', selectedTafsirId);
    await prefs.setString(
      'reminderSettings',
      jsonEncode(reminderSettings.toJson()),
    );
    await prefs.setString(
      'recentReads',
      jsonEncode(recentReads.map((e) => e.toJson()).toList()),
    );
    await _persistStats();
    await _persistBookmarks();
    await _persistSmartGoals();

    notifyListeners();
    if (syncNotifications) {
      unawaited(syncReminders());
    }
    return preview;
  }

  int completedGoalsCount([DateTime? now]) {
    final dt = now ?? DateTime.now();
    return smartGoals.where((g) => g.isCompletedForPeriod(dt)).length;
  }

  double overallGoalsProgress([DateTime? now]) {
    if (smartGoals.isEmpty) return 0.0;
    final dt = now ?? DateTime.now();
    final sum = smartGoals.fold<double>(
      0.0,
      (acc, g) => acc + g.progressRatio(dt),
    );
    return (sum / smartGoals.length).clamp(0.0, 1.0);
  }

  int _resolveTargetAyahCount({
    int? targetSurahId,
    int? targetJuz,
    int? customAyahCount,
  }) {
    if (customAyahCount != null && customAyahCount > 0) return customAyahCount;
    if (targetJuz != null) {
      var count = 0;
      for (final surah in repository.surahs) {
        for (final ayah in surah.ayahs) {
          if (ayah.juz == targetJuz) count++;
        }
      }
      if (count > 0) return count;
    }
    if (targetSurahId != null) {
      final surah = repository.getSurah(targetSurahId);
      if (surah != null && surah.ayahs.isNotEmpty) {
        return surah.ayahs.length;
      }
    }
    return 10;
  }

  bool _applyGoalProgress({
    required int surahId,
    required int ayahNumber,
  }) {
    if (smartGoals.isEmpty) return false;
    final now = DateTime.now();
    final surah = repository.getSurah(surahId);
    int? ayahJuz;
    int? ayahPage;
    if (surah != null) {
      for (final a in surah.ayahs) {
        if (a.numberInSurah == ayahNumber) {
          ayahJuz = a.juz;
          ayahPage = a.page;
          break;
        }
      }
    }
    final ayahKey = '$surahId:$ayahNumber';
    var changed = false;

    for (var i = 0; i < smartGoals.length; i++) {
      final g = smartGoals[i];
      if (g.isCompletedForPeriod(now)) continue;

      final matchesSurah =
          g.matchesAyahInRange(surahId, ayahNumber, ayahPage: ayahPage);
      final matchesJuz =
          g.targetJuz != null && ayahJuz != null && g.targetJuz == ayahJuz;
      final matchesGeneral = g.targetSurahId == null &&
          g.targetJuz == null &&
          !g.hasPageRange;

      if (matchesSurah || matchesJuz || matchesGeneral) {
        final updated = g.recordAyahProgress(now, ayahKey);
        if (updated.completedAyahKeys.length != g.completedAyahKeys.length ||
            updated.isCompletedForPeriod(now) != g.isCompletedForPeriod(now) ||
            updated.lastSurahId != g.lastSurahId ||
            updated.lastAyahNumber != g.lastAyahNumber) {
          smartGoals[i] = updated;
          changed = true;
        }
      }
    }
    return changed;
  }

  Future<void> recordGoalProgress({
    required int surahId,
    required int ayahNumber,
  }) async {
    if (_applyGoalProgress(surahId: surahId, ayahNumber: ayahNumber)) {
      notifyListeners();
      await _persistSmartGoals();
    }
  }

  /// Records multiple actually-recited ayahs (e.g. from AI recitation) in one
  /// atomic state update and persistence write.
  Future<void> recordGoalProgressBatch(
    Iterable<({int surahId, int ayahNumber})> ayahs,
  ) async {
    var changed = false;
    for (final item in ayahs) {
      if (_applyGoalProgress(
        surahId: item.surahId,
        ayahNumber: item.ayahNumber,
      )) {
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
      await _persistSmartGoals();
    }
  }

  /// Returns goals that have at least one completed session or period.
  List<SmartGoal> get completedGoalsForHistory => smartGoals
      .where(
        (g) =>
            g.completedPeriods.isNotEmpty ||
            g.lastCompletedKey != null ||
            g.manuallyCompletedSessions.isNotEmpty,
      )
      .toList();

  Future<void> saveSmartGoal(SmartGoal goal) async {
    smartGoals.insert(0, goal);
    notifyListeners();
    await _persistSmartGoals();
  }

  Future<void> addSmartGoal({
    required String title,
    required SmartGoalCategory category,
    required SmartGoalFrequency frequency,
    int? targetSurahId,
    int? targetJuz,
    int? startAyah,
    int? endAyah,
    int? targetAyahCount,
  }) async {
    int resolvedCount;
    if (targetSurahId != null && startAyah != null && endAyah != null) {
      resolvedCount = (endAyah - startAyah + 1).clamp(1, 6236);
    } else {
      resolvedCount = _resolveTargetAyahCount(
        targetSurahId: targetSurahId,
        targetJuz: targetJuz,
        customAyahCount: targetAyahCount,
      );
    }
    await saveSmartGoal(
      SmartGoal(
        id: 'goal-${DateTime.now().millisecondsSinceEpoch}',
        title: title.trim(),
        category: category,
        frequency: frequency,
        targetSurahId: targetSurahId,
        targetJuz: targetJuz,
        startAyah: startAyah,
        endAyah: endAyah,
        targetAyahCount: resolvedCount,
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<void> toggleSmartGoalCompletion(String goalId) async {
    final idx = smartGoals.indexWhere((g) => g.id == goalId);
    if (idx < 0) return;
    final goal = smartGoals[idx];
    final now = DateTime.now();
    smartGoals[idx] = goal.toggleCompletion(now);
    notifyListeners();
    await _persistSmartGoals();
  }

  Future<void> updateSmartGoal(SmartGoal updated) async {
    final idx = smartGoals.indexWhere((g) => g.id == updated.id);
    if (idx < 0) return;
    smartGoals[idx] = updated;
    notifyListeners();
    await _persistSmartGoals();
  }

  Future<void> markGoalSessionCompleted(
    String goalId,
    int sessionIndex, {
    bool completesGoalForPeriod = false,
    DateTime? now,
  }) async {
    final idx = smartGoals.indexWhere((g) => g.id == goalId);
    if (idx < 0) return;
    final goal = smartGoals[idx];
    final dt = now ?? DateTime.now();
    final nextManual = {...goal.manuallyCompletedSessions, sessionIndex};
    if (completesGoalForPeriod) {
      final periodKey = goal.currentPeriodKey(dt);
      final updatedPeriods = [...goal.completedPeriods];
      if (!updatedPeriods.contains(periodKey)) {
        updatedPeriods.add(periodKey);
      }
      smartGoals[idx] = goal.copyWith(
        manuallyCompletedSessions: nextManual,
        lastCompletedKey: periodKey,
        completedPeriods: updatedPeriods,
      );
    } else {
      smartGoals[idx] = goal.copyWith(manuallyCompletedSessions: nextManual);
    }
    notifyListeners();
    await _persistSmartGoals();
  }

  Future<void> unmarkGoalSessionCompleted(
    String goalId,
    int sessionIndex, {
    bool undoPeriodCompletion = false,
    DateTime? now,
  }) async {
    final idx = smartGoals.indexWhere((g) => g.id == goalId);
    if (idx < 0) return;
    final goal = smartGoals[idx];
    final dt = now ?? DateTime.now();
    final nextManual = {...goal.manuallyCompletedSessions}..remove(sessionIndex);
    if (undoPeriodCompletion) {
      final periodKey = goal.currentPeriodKey(dt);
      final updatedPeriods = [...goal.completedPeriods]..remove(periodKey);
      smartGoals[idx] = goal.copyWith(
        manuallyCompletedSessions: nextManual,
        clearCompleted: goal.lastCompletedKey == periodKey,
        completedPeriods: updatedPeriods,
      );
    } else {
      smartGoals[idx] = goal.copyWith(manuallyCompletedSessions: nextManual);
    }
    notifyListeners();
    await _persistSmartGoals();
  }

  Future<void> deleteSmartGoal(String goalId) async {
    smartGoals.removeWhere((g) => g.id == goalId);
    notifyListeners();
    await _persistSmartGoals();
  }

  Future<void> _persistSmartGoals() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'smartGoals',
      jsonEncode(smartGoals.map((g) => g.toJson()).toList()),
    );
  }

  Future<void> updateSettings({
    int? dailyGoal,
    double? fontSize,
  }) async {
    if (dailyGoal != null) dailyGoalMinutes = dailyGoal;
    if (fontSize != null) quranFontSize = fontSize;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('dailyGoalMinutes', dailyGoalMinutes);
    await prefs.setDouble('quranFontSize', quranFontSize);
  }

  Future<void> _persistStats() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('currentStreak', currentStreak);
    await prefs.setInt('bestStreak', bestStreak);
    await prefs.setInt('todayMinutes', todayMinutes);
    await prefs.setInt('weeklyAyahsCount', weeklyAyahsCount);
    await prefs.setInt('totalMinutes', totalMinutes);
    await prefs.setInt('activeDaysCount', activeDaysCount);
    await prefs.setInt('correctWordsCount', correctWordsCount);
    await prefs.setInt('totalAttemptedWords', totalAttemptedWords);
    await prefs.setString(
      'dailyActivityMinutes',
      jsonEncode(dailyActivityMinutes),
    );
    await prefs.setString(
      'mistakes',
      jsonEncode(mistakes.map((m) => m.toJson()).toList()),
    );
    await prefs.setString(
      'weeklyAccuracyHistory',
      jsonEncode(
        weeklyAccuracyHistory.map((k, v) => MapEntry(k, v.toJson())),
      ),
    );
    await prefs.setString(
      'mistakeCounts',
      jsonEncode(mistakeCounts),
    );
  }

  void _attachBackgroundUpdateListeners() {
    if (!UpdateBackgroundService.isSupported || _backgroundUpdateEnabled) {
      return;
    }
    _backgroundUpdateEnabled = true;

    _bgProgressSub?.cancel();
    _bgProgressSub = UpdateBackgroundService.onProgress.listen((event) {
      if (event == null) return;
      isDownloadingUpdate = true;
      updateError = null;
      updateDownloadProgress =
          (event['progress'] as num?)?.toDouble() ?? updateDownloadProgress;
      updateReceivedBytes =
          (event['receivedBytes'] as num?)?.toInt() ?? updateReceivedBytes;
      updateTotalBytes =
          (event['totalBytes'] as num?)?.toInt() ?? updateTotalBytes;
      notifyListeners();
    });

    _bgCompletedSub?.cancel();
    _bgCompletedSub = UpdateBackgroundService.onCompleted.listen((event) async {
      if (event == null) return;
      final path = event['path'] as String?;
      isDownloadingUpdate = false;
      updateDownloadProgress = 1.0;
      updateError = null;
      if (path != null && path.isNotEmpty) {
        downloadedUpdateApkPath = path;
        notifyListeners();
        try {
          await updateService.installApkFile(path);
        } catch (e) {
          updateError = 'تعذّر فتح مثبّت التحديث: $e';
          notifyListeners();
        }
      } else {
        notifyListeners();
      }
    });

    _bgErrorSub?.cancel();
    _bgErrorSub = UpdateBackgroundService.onError.listen((event) {
      if (event == null) return;
      isDownloadingUpdate = false;
      updateReceivedBytes =
          (event['receivedBytes'] as num?)?.toInt() ?? updateReceivedBytes;
      updateTotalBytes =
          (event['totalBytes'] as num?)?.toInt() ?? updateTotalBytes;
      updateDownloadProgress =
          (event['progress'] as num?)?.toDouble() ?? updateDownloadProgress;
      final cancelled = event['cancelled'] == true;
      final rawError = (event['error'] as String?) ?? 'تعذّر استكمال التحميل.';
      updateError = cancelled
          ? 'تم إيقاف التحميل مؤقتاً.'
          : 'توقف التحميل: $rawError';
      notifyListeners();
    });
  }

  Future<void> checkForUpdates({bool silent = false}) async {
    if (isCheckingUpdate) return;
    isCheckingUpdate = true;
    updateError = null;
    if (!silent) {
      updateStatusMessage = null;
    }
    notifyListeners();

    try {
      final info = await updateService.checkForUpdate(
        overrideCurrentVersion: currentAppVersion,
      );
      availableUpdate = info;
      if (info != null) {
        final partialBytes = await updateService.getPartialDownloadBytes(info);
        updateReceivedBytes = partialBytes;
        updateTotalBytes = info.assetSizeBytes;
        if (partialBytes > 0 && info.assetSizeBytes > 0) {
          updateDownloadProgress =
              (partialBytes / info.assetSizeBytes).clamp(0.0, 1.0);
        }
        final cached = await updateService.getCachedApkIfValid(info);
        if (cached != null) {
          downloadedUpdateApkPath = cached.path;
          updateDownloadProgress = 1.0;
        }
      }
      if (info == null && !silent) {
        updateStatusMessage = 'أنت تستخدم أحدث إصدار من التطبيق.';
      } else if (info != null && !silent) {
        updateStatusMessage = 'يتوفر إصدار جديد: ${info.displayVersion}';
      }
    } catch (e) {
      if (!silent) {
        updateError = 'تعذّر التحقق من التحديثات: $e';
      }
    } finally {
      isCheckingUpdate = false;
      notifyListeners();
    }
  }

  Future<void> downloadAndInstallUpdate() async {
    final update = availableUpdate;
    if (update == null || isDownloadingUpdate) return;

    isDownloadingUpdate = true;
    updateError = null;
    updateTotalBytes = update.assetSizeBytes;
    if (!hasPartialUpdateDownload) {
      updateDownloadProgress = 0.0;
    }
    notifyListeners();

    if (_backgroundUpdateEnabled && UpdateBackgroundService.isSupported) {
      try {
        await UpdateBackgroundService.startDownload(update);
        return;
      } catch (_) {
        // Fallback cleanly to in-process resumable download below.
      }
    }

    try {
      final path = await updateService.downloadAndInstallUpdate(
        update,
        onProgress: (p) {
          updateDownloadProgress = p;
          notifyListeners();
        },
      );
      downloadedUpdateApkPath = path;
    } catch (e) {
      try {
        updateReceivedBytes =
            await updateService.getPartialDownloadBytes(update);
        if (updateReceivedBytes > 0 && update.assetSizeBytes > 0) {
          updateDownloadProgress =
              (updateReceivedBytes / update.assetSizeBytes).clamp(0.0, 1.0);
        }
      } catch (_) {}
      updateError = hasPartialUpdateDownload
          ? 'توقف التحميل عند ${(updateDownloadProgress * 100).round()}%، يمكنك استكمال التحميل.'
          : 'فشل تحميل أو تثبيت التحديث: $e';
    } finally {
      isDownloadingUpdate = false;
      notifyListeners();
    }
  }

  Future<void> pauseUpdateDownload() async {
    if (!isDownloadingUpdate) return;
    if (_backgroundUpdateEnabled && UpdateBackgroundService.isSupported) {
      await UpdateBackgroundService.cancelDownload();
    }
    isDownloadingUpdate = false;
    updateError = 'تم إيقاف التحميل مؤقتاً.';
    notifyListeners();
  }

  /// Cancels any active download, deletes partial/cached files for the current
  /// update, resets progress to 0, and restarts downloading from scratch.
  Future<void> restartUpdateDownload() async {
    final update = availableUpdate;
    if (update == null) return;

    if (_backgroundUpdateEnabled && UpdateBackgroundService.isSupported) {
      await UpdateBackgroundService.cancelDownload();
    }
    isDownloadingUpdate = false;
    updateError = null;
    updateReceivedBytes = 0;
    updateDownloadProgress = 0.0;
    downloadedUpdateApkPath = null;
    notifyListeners();

    try {
      await updateService.deleteDownloadedUpdateFiles(update);
    } catch (_) {}

    await downloadAndInstallUpdate();
  }

  Future<void> retryInstallDownloadedUpdate() async {
    final path = downloadedUpdateApkPath;
    if (path == null) {
      await downloadAndInstallUpdate();
      return;
    }
    updateError = null;
    notifyListeners();
    try {
      await updateService.installApkFile(path);
    } catch (e) {
      updateError = 'تعذّر فتح مثبّت التحديث: $e';
      notifyListeners();
    }
  }

  void clearUpdateBanner() {
    updateError = null;
    downloadedUpdateApkPath = null;
    notifyListeners();
  }

  Future<void> dismissUpdate() async {
    final update = availableUpdate;
    if (update == null) return;
    dismissedUpdateTag = update.tagName;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('dismissedUpdateTag', update.tagName);
  }

  @override
  void dispose() {
    _bgProgressSub?.cancel();
    _bgCompletedSub?.cancel();
    _bgErrorSub?.cancel();
    super.dispose();
  }

  Future<void> refreshDownloadedTafsirs() async {
    downloadedTafsirIds = await tafsirService.listDownloadedIds();
    if (downloadedTafsirIds.isNotEmpty &&
        !downloadedTafsirIds.contains(selectedTafsirId)) {
      selectedTafsirId = downloadedTafsirIds.first;
    }
    notifyListeners();
  }

  Future<void> setSelectedTafsir(String id) async {
    selectedTafsirId = id;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('selectedTafsirId', id);
  }

  Future<void> downloadTafsir(String id) async {
    if (downloadingTafsirId != null) return;
    final edition = TafsirService.findEdition(id);
    if (edition == null) return;

    downloadingTafsirId = id;
    tafsirDownloadProgress = 0.0;
    tafsirError = null;
    notifyListeners();

    try {
      await tafsirService.downloadTafsir(
        edition,
        onProgress: (p) {
          tafsirDownloadProgress = p;
          notifyListeners();
        },
      );
      downloadedTafsirIds = {...downloadedTafsirIds, id};
      await setSelectedTafsir(id);
    } catch (e) {
      tafsirError = 'فشل تحميل التفسير: $e';
    } finally {
      downloadingTafsirId = null;
      notifyListeners();
    }
  }

  Future<void> deleteTafsir(String id) async {
    await tafsirService.deleteTafsir(id);
    downloadedTafsirIds =
        downloadedTafsirIds.where((element) => element != id).toSet();
    if (selectedTafsirId == id && downloadedTafsirIds.isNotEmpty) {
      await setSelectedTafsir(downloadedTafsirIds.first);
    } else {
      notifyListeners();
    }
  }

  Future<String?> getAyahTafsir({
    required int surahId,
    required int ayahNumber,
    String? tafsirId,
  }) async {
    final targetId = tafsirId ?? selectedTafsirId;
    if (!downloadedTafsirIds.contains(targetId)) {
      if (downloadedTafsirIds.isEmpty) return null;
      return tafsirService.getAyahTafsir(
        downloadedTafsirIds.first,
        surahId,
        ayahNumber,
      );
    }
    return tafsirService.getAyahTafsir(targetId, surahId, ayahNumber);
  }

  Future<void> saveVoiceProfile(VoiceProfile profile) async {
    voiceProfile = profile;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('voiceProfile', jsonEncode(profile.toJson()));
  }

  Future<void> resetVoiceCalibration() async {
    voiceProfile = const VoiceProfile.defaults();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('voiceProfile');
  }

  Future<void> dismissVoiceCalibrationPrompt() async {
    voiceCalibrationPromptDismissed = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('voiceCalibrationPromptDismissed', true);
  }
}
