import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/data/repositories/quran_repository.dart';
import 'package:quran_ai/data/services/app_update_service.dart';
import 'package:quran_ai/data/services/groq_whisper_service.dart';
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
  String? updateError;
  String? updateStatusMessage;
  String? dismissedUpdateTag;

  // Reading / Wird state (defaults match reference screenshots: Al-Baqarah, Ayah 1, Page 2)
  int lastSurahId = 2;
  int lastAyahNumber = 1;
  int lastPage = 2;

  // Progress & Journey stats
  int currentStreak = 1;
  int bestStreak = 1;
  int dailyGoalMinutes = 10;
  int todayMinutes = 4;
  int weeklyAyahsCount = 10;
  int totalMinutes = 4;
  int activeDaysCount = 1;
  int correctWordsCount = 45;
  int totalAttemptedWords = 45;

  /// ISO date (yyyy-MM-dd) -> minutes recited
  Map<String, int> dailyActivityMinutes = {};

  // Preferences
  QuranRiwayah riwayah = QuranRiwayah.hafs;
  String selectedReciterId = 'husary';
  double quranFontSize = 25.0;
  MushafDisplayMode mushafDisplayMode = MushafDisplayMode.cards;
  RecitationEngine recitationEngine = RecitationEngine.tarteelWhisper;
  TarteelModelVariant tarteelModelVariant = TarteelModelVariant.tiny;
  String groqApiKey = '';
  ThemeMode themeMode = ThemeMode.system;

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
  })  : whisperService = whisperService ?? WhisperQuranService(),
        groqService = groqService ?? GroqWhisperService(),
        updateService = updateService ?? AppUpdateService(),
        tafsirService = tafsirService ?? TafsirService();

  double get accuracyPercent {
    if (totalAttemptedWords == 0) return 100.0;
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

    currentStreak = prefs.getInt('currentStreak') ?? 1;
    bestStreak = prefs.getInt('bestStreak') ?? 1;
    dailyGoalMinutes = prefs.getInt('dailyGoalMinutes') ?? 10;
    todayMinutes = prefs.getInt('todayMinutes') ?? 4;
    weeklyAyahsCount = prefs.getInt('weeklyAyahsCount') ?? 10;
    totalMinutes = prefs.getInt('totalMinutes') ?? 4;
    activeDaysCount = prefs.getInt('activeDaysCount') ?? 1;
    correctWordsCount = prefs.getInt('correctWordsCount') ?? 45;
    totalAttemptedWords = prefs.getInt('totalAttemptedWords') ?? 45;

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

    final activityStr = prefs.getString('dailyActivityMinutes');
    if (activityStr != null) {
      final decoded = jsonDecode(activityStr) as Map<String, dynamic>;
      dailyActivityMinutes =
          decoded.map((k, v) => MapEntry(k, (v as num).toInt()));
    } else {
      dailyActivityMinutes[_dateKey(DateTime.now())] = todayMinutes;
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
          targetSurahId: 18,
          targetAyahCount: 110,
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
      unawaited(checkForUpdates(silent: true));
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

    Future.microtask(notifyListeners);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'recentReads',
      jsonEncode(recentReads.map((e) => e.toJson()).toList()),
    );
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

    final todayKey = _dateKey(DateTime.now());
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

    for (final m in newMistakes) {
      final exists = mistakes.any((existing) =>
          existing.surahId == m.surahId &&
          existing.ayahNumber == m.ayahNumber &&
          existing.expectedWord == m.expectedWord &&
          existing.type == m.type);
      if (!exists) {
        mistakes.insert(0, m);
      }
    }

    notifyListeners();
    await _persistStats();
  }

  Future<void> resolveMistake(String id) async {
    mistakes.removeWhere((m) => m.id == id);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'mistakes',
      jsonEncode(mistakes.map((m) => m.toJson()).toList()),
    );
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
    if (surah != null) {
      for (final a in surah.ayahs) {
        if (a.numberInSurah == ayahNumber) {
          ayahJuz = a.juz;
          break;
        }
      }
    }
    final ayahKey = '$surahId:$ayahNumber';
    var changed = false;

    for (var i = 0; i < smartGoals.length; i++) {
      final g = smartGoals[i];
      if (g.isCompletedForPeriod(now)) continue;

      final matchesSurah = g.targetSurahId != null && g.targetSurahId == surahId && g.targetJuz == null;
      final matchesJuz = g.targetJuz != null && ayahJuz != null && g.targetJuz == ayahJuz;
      final matchesGeneral = g.targetSurahId == null && g.targetJuz == null;

      if (matchesSurah || matchesJuz || matchesGeneral) {
        final updated = g.recordAyahProgress(now, ayahKey);
        if (updated.completedAyahKeys.length != g.completedAyahKeys.length ||
            updated.isCompletedForPeriod(now) != g.isCompletedForPeriod(now)) {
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

  Future<void> addSmartGoal({
    required String title,
    required SmartGoalCategory category,
    required SmartGoalFrequency frequency,
    int? targetSurahId,
    int? targetJuz,
    int? targetAyahCount,
  }) async {
    final resolvedCount = _resolveTargetAyahCount(
      targetSurahId: targetSurahId,
      targetJuz: targetJuz,
      customAyahCount: targetAyahCount,
    );
    smartGoals.insert(
      0,
      SmartGoal(
        id: 'goal-${DateTime.now().millisecondsSinceEpoch}',
        title: title.trim(),
        category: category,
        frequency: frequency,
        targetSurahId: targetSurahId,
        targetJuz: targetJuz,
        targetAyahCount: resolvedCount,
        createdAt: DateTime.now(),
      ),
    );
    notifyListeners();
    await _persistSmartGoals();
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
    updateDownloadProgress = 0.0;
    updateError = null;
    notifyListeners();

    try {
      await updateService.downloadAndInstallUpdate(
        update,
        onProgress: (p) {
          updateDownloadProgress = p;
          notifyListeners();
        },
      );
    } catch (e) {
      updateError = 'فشل تحميل أو تثبيت التحديث: $e';
    } finally {
      isDownloadingUpdate = false;
      notifyListeners();
    }
  }

  Future<void> dismissUpdate() async {
    final update = availableUpdate;
    if (update == null) return;
    dismissedUpdateTag = update.tagName;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('dismissedUpdateTag', update.tagName);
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
