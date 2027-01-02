import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/core/utils/arabic_normalizer.dart';
import 'package:quran_ai/core/utils/goal_sessions_helper.dart';
import 'package:quran_ai/core/utils/tajweed_colorizer.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/data/repositories/quran_repository.dart';
import 'package:quran_ai/data/services/app_update_service.dart';
import 'package:quran_ai/data/services/backup_service.dart';
import 'package:quran_ai/data/services/mutashabihat_service.dart';
import 'package:quran_ai/data/services/tafsir_service.dart';
import 'package:quran_ai/data/services/voice_calibration_service.dart';
import 'package:quran_ai/data/services/whisper_quran_service.dart';
import 'package:quran_ai/main.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/screens/add_goal_screen.dart';
import 'package:quran_ai/ui/screens/goal_completions_screen.dart';
import 'package:quran_ai/ui/screens/goal_detail_screen.dart';
import 'package:quran_ai/ui/screens/goal_sessions_screen.dart';
import 'package:quran_ai/ui/screens/home_screen.dart';
import 'package:quran_ai/ui/screens/journey_screen.dart';
import 'package:quran_ai/ui/screens/reader_screen.dart';
import 'package:quran_ai/ui/widgets/tafsir_sheet.dart';

void main() {
  group('ArabicNormalizer & RecitationAligner (DP Levenshtein)', () {
    test('normalizes Uthmani diacritics and Alef variants', () {
      const uthmani = 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ';
      final normalized = ArabicNormalizer.normalize(uthmani);
      expect(normalized, 'بسم الله الرحمن الرحيم');
    });

    test('aligns exact recitation as all correct', () {
      const expected = 'الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ';
      const spoken = 'الحمد لله رب العالمين';
      final result = RecitationAligner.align(
        expectedUthmaniText: expected,
        spokenText: spoken,
      );
      expect(result.length, 4);
      expect(result.every((w) => w.status == WordMatchStatus.correct), isTrue);
    });

    test('detects wrong word and skipped/missed word', () {
      const expected = 'الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ';
      const spokenSkipped = 'الحمد رب العالمين';
      final skippedRes = RecitationAligner.align(
        expectedUthmaniText: expected,
        spokenText: spokenSkipped,
      );
      expect(skippedRes[1].status, WordMatchStatus.missed);
      expect(skippedRes[2].status, WordMatchStatus.correct);

      const spokenWrong = 'الحمد لله مالك العالمين';
      final wrongRes = RecitationAligner.align(
        expectedUthmaniText: expected,
        spokenText: spokenWrong,
      );
      expect(wrongRes[2].status, WordMatchStatus.wrong);
    });

    test('continuously aligns across multiple consecutive ayahs', () {
      const ayahs = [
        'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
        'الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ',
      ];
      final multi = RecitationAligner.alignAcrossAyahs(
        ayahTexts: ayahs,
        startAyahIndex: 0,
        spokenText: 'بسم الله الرحمن الرحيم الحمد لله رب العالمين',
      );
      expect(multi.alignments.length, 2);
      expect(multi.activeAyahIndex, 1);
      expect(
        multi.alignments[0]!.every((w) => w.status == WordMatchStatus.correct),
        isTrue,
      );
      expect(
        multi.alignments[1]!.every((w) => w.status == WordMatchStatus.correct),
        isTrue,
      );
    });

    test('resyncs to next ayah even if ayah 1 had noise or missed words, and normalizes Muqattaat', () {
      expect(ArabicNormalizer.normalizeSpoken('الف لام ميم'), 'الم');

      const ayahs = [
        'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
        'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَٰلَمِينَ',
      ];
      final multi = RecitationAligner.alignAcrossAyahs(
        ayahTexts: ayahs,
        startAyahIndex: 0,
        spokenText: 'اعوذ بسم الله الرحمن الحمد لله رب العالمين',
      );
      expect(multi.activeAyahIndex, 1);
      expect(
        multi.alignments[1]!.every((w) => w.status == WordMatchStatus.correct),
        isTrue,
      );
    });

    test('advances cursor sequentially 1 -> 2 -> 3 with consumedWordsBeforeActive', () {
      const ayahs = [
        'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
        'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَٰلَمِينَ',
        'ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
      ];
      final step1 = RecitationAligner.alignAcrossAyahs(
        ayahTexts: ayahs,
        startAyahIndex: 0,
        spokenText: 'بسم الله الرحمن الرحيم',
      );
      expect(step1.activeAyahIndex, 1);
      expect(step1.consumedWordsBeforeActive, 4);

      final step2 = RecitationAligner.alignAcrossAyahs(
        ayahTexts: ayahs,
        startAyahIndex: step1.activeAyahIndex,
        spokenText: 'الحمد لله رب العالمين الرحمن',
      );
      expect(step2.activeAyahIndex, 2);
      expect(step2.consumedWordsBeforeActive, 4);
      expect(step2.alignments[2]![0].status, WordMatchStatus.correct);
      expect(step2.alignments[2]![1].status, WordMatchStatus.pending);

      final sliced = WhisperQuranService.sliceUnconsumedWords(
        'بسم الله الرحمن الرحيم الحمد لله رب العالمين',
        4,
      );
      expect(sliced, 'الحمد لله رب العالمين');
    });
  });

  group('MutashabihatService', () {
    test('finds verses matching phrase tokens', () {
      final surahs = [
        const Surah(
          id: 2,
          name: 'سورة البقرة',
          englishName: 'Al-Baqarah',
          revelationType: 'Medinan',
          startPage: 2,
          ayahs: [
            Ayah(
              numberInSurah: 25,
              globalNumber: 32,
              text: 'وَبَشِّرِ الَّذِينَ آمَنُوا وَعَمِلُوا الصَّالِحَاتِ',
              juz: 1,
              page: 5,
            ),
          ],
        ),
      ];
      final matches = MutashabihatService.searchByPhrase(
        surahs: surahs,
        phrase: 'الذين آمنوا وعملوا الصالحات',
      );
      expect(matches.length, 1);
      expect(matches.first.surah.id, 2);
    });
  });

  group('QuranAiApp Widget & State Tests', () {
    testWidgets('renders 4 navigation tabs and switches Mushaf modes & RecitationEngine', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repo = QuranRepository();
      repo.loadFromMemory(
        surahs: const [
          Surah(
            id: 2,
            name: 'سورة البقرة',
            englishName: 'Al-Baqarah',
            revelationType: 'Medinan',
            startPage: 2,
            ayahs: [
              Ayah(
                numberInSurah: 1,
                globalNumber: 8,
                text: 'الم',
                juz: 1,
                page: 2,
              ),
            ],
          ),
        ],
        reciters: const [
          Reciter(
            id: 'husary',
            nameAr: 'محمود خليل الحصري',
            nameEn: 'Al-Husary',
            style: 'مرتل',
            baseUrl: 'https://everyayah.com/data/Husary_128kbps/',
            riwayah: QuranRiwayah.hafs,
          ),
          Reciter(
            id: 'yassin_warsh',
            nameAr: 'ياسين الجزائري',
            nameEn: 'Yassin Al-Jazaery',
            style: 'مرتل • ورش عن نافع',
            baseUrl: 'https://everyayah.com/data/warsh/warsh_yassin_al_jazaery_64kbps/',
            riwayah: QuranRiwayah.warsh,
          ),
        ],
        warshVerses: const {
          '2:1': 'ا۬لمٓ',
        },
      );

      expect(repo.getAyahsForPage(2).length, 1);
      final voiceHits = repo.voiceSearchAyahs('الم');
      expect(voiceHits.length, 1);
      expect(voiceHits.first.surah.id, 2);

      final appState = AppState(repository: repo);
      await appState.initialize(skipAssetLoad: true);

      // Test Riwayah switching (Hafs -> Warsh -> Hafs)
      expect(appState.riwayah, QuranRiwayah.hafs);
      expect(appState.currentReciter.id, 'husary');
      await appState.setRiwayah(QuranRiwayah.warsh, skipAssetLoad: true);
      expect(appState.riwayah, QuranRiwayah.warsh);
      expect(appState.currentReciter.id, 'yassin_warsh');
      expect(
        repo.getAyahText(2, repo.getSurah(2)!.ayahs.first, QuranRiwayah.warsh),
        'ا۬لمٓ',
      );
      await appState.setRiwayah(QuranRiwayah.hafs, skipAssetLoad: true);
      expect(appState.riwayah, QuranRiwayah.hafs);
      expect(appState.currentReciter.id, 'husary');

      // Test SmartGoals CRUD & Automatic Goal Tracking
      final initialGoals = appState.smartGoals.length;
      await appState.addSmartGoal(
        title: 'آية يومية من البقرة',
        category: SmartGoalCategory.read,
        frequency: SmartGoalFrequency.daily,
        targetSurahId: 2,
        targetAyahCount: 1,
      );
      expect(appState.smartGoals.length, initialGoals + 1);
      final addedId = appState.smartGoals.first.id;
      expect(appState.smartGoals.first.isCompletedForPeriod(DateTime.now()), isFalse);
      await appState.recordGoalProgress(surahId: 2, ayahNumber: 1);
      expect(appState.smartGoals.first.isCompletedForPeriod(DateTime.now()), isTrue);
      expect(appState.smartGoals.first.streakCount(DateTime.now()), 1);
      await appState.toggleSmartGoalCompletion(addedId);
      expect(appState.smartGoals.first.isCompletedForPeriod(DateTime.now()), isFalse);
      await appState.deleteSmartGoal(addedId);
      expect(appState.smartGoals.length, initialGoals);

      // Test recentReads updates only on commitRecentRead (on exit), not during updateLastRead
      final beforeCount = appState.recentReads.length;
      await appState.updateLastRead(surahId: 2, ayahNumber: 1, page: 2);
      expect(appState.recentReads.length, beforeCount);

      for (var i = 1; i <= 6; i++) {
        await appState.commitRecentRead(surahId: 2, ayahNumber: i, page: 2);
      }
      expect(appState.recentReads.length, 5);
      expect(appState.recentReads.first.ayahNumber, 6);
      expect(appState.recentReads.last.ayahNumber, 2);
      await appState.commitRecentRead(surahId: 2, ayahNumber: 3, page: 2);
      expect(appState.recentReads.length, 5);
      expect(appState.recentReads.first.ayahNumber, 3);

      expect(appState.mushafDisplayMode, MushafDisplayMode.cards);
      await appState.setMushafDisplayMode(MushafDisplayMode.paperContinuous);
      expect(appState.mushafDisplayMode, MushafDisplayMode.paperContinuous);
      await appState.setMushafDisplayMode(MushafDisplayMode.paperPaged);
      expect(appState.mushafDisplayMode, MushafDisplayMode.paperPaged);
      await appState.setMushafDisplayMode(MushafDisplayMode.cards);

      expect(appState.recitationEngine, RecitationEngine.tarteelWhisper);
      await appState.setRecitationEngine(RecitationEngine.groqWhisper);
      expect(appState.recitationEngine, RecitationEngine.groqWhisper);
      await appState.setGroqApiKey('  gsk_test_123  ');
      expect(appState.groqApiKey, 'gsk_test_123');
      expect(TarteelModelVariant.tiny.sizeLabel, '42 MB');
      expect(TarteelModelVariant.base.sizeLabel, '81 MB');
      await appState.setRecitationEngine(RecitationEngine.localSpeech);
      expect(appState.recitationEngine, RecitationEngine.localSpeech);

      expect(appState.themeMode, ThemeMode.system);
      await appState.setThemeMode(ThemeMode.light);
      expect(appState.themeMode, ThemeMode.light);
      AppColors.syncBrightness(Brightness.light);
      expect(AppColors.isDark, isFalse);
      await appState.setThemeMode(ThemeMode.dark);
      expect(appState.themeMode, ThemeMode.dark);
      AppColors.syncBrightness(Brightness.dark);
      expect(AppColors.isDark, isTrue);

      await tester.pumpWidget(QuranAiApp(appState: appState, showSplash: false));
      await tester.pumpAndSettle();

      expect(find.text('Quran AI'), findsOneWidget);
      expect(find.text('واصل التلاوة'), findsOneWidget);
      expect(find.text('الرئيسية'), findsOneWidget);
      expect(find.text('المصحف'), findsOneWidget);
      expect(find.text('المراجعة'), findsOneWidget);
      expect(find.text('رحلتي'), findsOneWidget);

      await tester.tap(find.text('المراجعة'));
      await tester.pumpAndSettle();
      expect(find.text('لا توجد أخطاء بعد'), findsOneWidget);

      await tester.tap(find.text('رحلتي'));
      await tester.pumpAndSettle();
      expect(find.text('السلسلة الحالية'), findsOneWidget);
    });

    test('reciters.json excludes afasy/sudais and includes Warsh reciters', () {
      final raw = File('assets/data/reciters.json').readAsStringSync();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final reciters = (decoded['reciters'] as List<dynamic>)
          .map((e) => Reciter.fromJson(e as Map<String, dynamic>))
          .toList();

      expect(reciters.any((r) => r.id == 'afasy'), isFalse);
      expect(reciters.any((r) => r.id == 'sudais'), isFalse);
      expect(reciters.where((r) => r.riwayah == QuranRiwayah.hafs).isNotEmpty, isTrue);
      expect(reciters.where((r) => r.riwayah == QuranRiwayah.warsh).length, greaterThanOrEqualTo(3));
    });

    test('AppUpdateService compares versions and parses Google Drive manifest JSON', () {
      expect(
        AppUpdateService.isNewerVersion(latestRaw: 'v1.0.4+5', currentRaw: '1.0.3+4'),
        isTrue,
      );
      expect(
        AppUpdateService.isNewerVersion(latestRaw: 'v1.0.4+6', currentRaw: '1.0.4+5'),
        isTrue,
      );
      expect(
        AppUpdateService.isNewerVersion(latestRaw: 'v1.0.4+5', currentRaw: '1.0.4+5'),
        isFalse,
      );

      final parsed = AppUpdateService.parseDriveManifestJson(
        {
          'version': '1.0.5',
          'buildNumber': 6,
          'tagName': 'v1.0.5+6',
          'apkUrl': 'https://drive.usercontent.google.com/download?id=abc&export=download&confirm=t',
          'releaseNotes': 'تحسينات جديدة',
          'sizeBytes': 25 * 1024 * 1024,
        },
        currentVersionRaw: '1.0.4+5',
      );
      expect(parsed, isNotNull);
      expect(parsed!.displayVersion, '1.0.5+6');
      expect(
        parsed.downloadUrl,
        'https://drive.usercontent.google.com/download?id=abc&export=download&confirm=t',
      );
      expect(parsed.formattedSize, '25.0 MB');
    });

    test('WhisperQuranService builds valid WAV headers and computes RMS', () {
      final silence = Uint8List(320); // 160 PCM16 samples of 0
      expect(WhisperQuranService.computePcm16Rms(silence), 0.0);

      final wav = WhisperQuranService.buildWavBytes(silence);
      expect(wav.length, 44 + 320);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');
    });

    test('Surah.cleanSurahName normalizes Uthmani sukun across all 114 surahs', () {
      final raw = File('assets/data/quran_uthmani.json').readAsStringSync();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final surahs = (decoded['surahs'] as List<dynamic>)
          .map((e) => Surah.fromJson(e as Map<String, dynamic>))
          .toList();

      expect(surahs.length, 114);
      for (final s in surahs) {
        expect(s.name.contains('\u06e1'), isFalse);
        expect(s.name.contains('\u0671'), isFalse);
      }
      expect(surahs[2].name, 'سُورَةُ آلِ عِمْرَانَ');
      expect(surahs[5].name, 'سُورَةُ الأَنْعَامِ');
    });

    testWidgets('switching ThemeMode syncs Theme.of(context).brightness and AppColors immediately',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repo = QuranRepository();
      repo.loadFromMemory(
        surahs: const [
          Surah(
            id: 2,
            name: 'سورة البقرة',
            englishName: 'Al-Baqarah',
            revelationType: 'Medinan',
            startPage: 2,
            ayahs: [
              Ayah(
                numberInSurah: 1,
                globalNumber: 8,
                text: 'الم',
                juz: 1,
                page: 2,
              ),
            ],
          ),
        ],
        reciters: const [
          Reciter(
            id: 'husary',
            nameAr: 'محمود خليل الحصري',
            nameEn: 'Al-Husary',
            style: 'مرتل',
            baseUrl: 'https://everyayah.com/data/Husary_128kbps/',
            riwayah: QuranRiwayah.hafs,
          ),
        ],
      );
      final appState = AppState(repository: repo);
      await appState.initialize(skipAssetLoad: true);

      await tester.pumpWidget(QuranAiApp(appState: appState, showSplash: false));
      await tester.pumpAndSettle();

      await appState.setThemeMode(ThemeMode.dark);
      await tester.pump();
      final darkScaffoldContext = tester.element(find.byType(Scaffold).first);
      expect(Theme.of(darkScaffoldContext).brightness, Brightness.dark);
      expect(AppColors.isDark, isTrue);

      await appState.setThemeMode(ThemeMode.light);
      await tester.pump();
      final lightScaffoldContext = tester.element(find.byType(Scaffold).first);
      expect(Theme.of(lightScaffoldContext).brightness, Brightness.light);
      expect(AppColors.isDark, isFalse);

      await appState.setThemeMode(ThemeMode.dark);
      await tester.pump();
      final backToDarkContext = tester.element(find.byType(Scaffold).first);
      expect(Theme.of(backToDarkContext).brightness, Brightness.dark);
      expect(AppColors.isDark, isTrue);
    });

    testWidgets('update dialog explains background update and closes immediately on Update tap',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repo = QuranRepository();
      repo.loadFromMemory(surahs: const [], reciters: const []);
      final fakeUpdate = _FakeUpdateService();
      final appState = AppState(repository: repo, updateService: fakeUpdate);
      await appState.initialize(skipAssetLoad: true);

      appState.availableUpdate = const AppUpdateInfo(
        tagName: 'v1.0.15+16',
        latestVersion: '1.0.15',
        latestBuildNumber: 16,
        downloadUrl: 'https://example.com/app.apk',
        releaseNotes: 'تحسينات جديدة',
        assetSizeBytes: 120 * 1024 * 1024,
      );

      await tester.pumpWidget(QuranAiApp(appState: appState, showSplash: false));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.textContaining('يعمل التحديث في الخلفية داخل التطبيق'),
        findsOneWidget,
      );
      expect(find.text('تحديث الآن'), findsOneWidget);

      await tester.tap(find.text('تحديث الآن'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(fakeUpdate.downloadStarted, isTrue);
    });

    test('TafsirService parses payloads and saves/reads/deletes offline tafsirs', () async {
      final cloudParsed = TafsirService.parseAlquranCloudPayload(jsonEncode({
        'data': {
          'surahs': [
            {
              'number': 1,
              'ayahs': [
                {'numberInSurah': 1, 'text': '<p>تفسير الفاتحة</p>'},
              ],
            },
          ],
        },
      }));
      expect(cloudParsed['1:1'], 'تفسير الفاتحة');

      final spa5kParsed = TafsirService.parseSpa5kSurahPayload(
        jsonEncode([
          {'surah': 2, 'ayah': 255, 'text': 'آية الكرسي<br/>تفسير عظيم'},
        ]),
      );
      expect(spa5kParsed['2:255'], 'آية الكرسي\nتفسير عظيم');

      final tmpDir = Directory.systemTemp.createTempSync('tafsir_test_');
      try {
        final service = TafsirService(baseDir: tmpDir);
        await service.saveTafsirMap('ar.muyassar', {'2:1': 'الم: حروف مقطعة'});
        final ids = await service.listDownloadedIds();
        expect(ids, contains('ar.muyassar'));
        expect(await service.getAyahTafsir('ar.muyassar', 2, 1), 'الم: حروف مقطعة');

        await service.deleteTafsir('ar.muyassar');
        expect(await service.listDownloadedIds(), isEmpty);
      } finally {
        tmpDir.deleteSync(recursive: true);
      }
    });

    testWidgets('long-pressing ayah number opens TafsirBottomSheet and displays offline tafsir',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final tmpDir = Directory.systemTemp.createTempSync('tafsir_widget_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final tafsirService = TafsirService(baseDir: tmpDir);
      final repo = QuranRepository();
      const surah = Surah(
        id: 2,
        name: 'سورة البقرة',
        englishName: 'Al-Baqarah',
        revelationType: 'Medinan',
        startPage: 2,
        ayahs: [
          Ayah(
            numberInSurah: 1,
            globalNumber: 8,
            text: 'الم',
            juz: 1,
            page: 2,
          ),
        ],
      );
      repo.loadFromMemory(surahs: const [surah], reciters: const []);
      final appState = AppState(repository: repo, tafsirService: tafsirService);

      await tester.runAsync(() async {
        await tafsirService.saveTafsirMap(
          'ar.muyassar',
          {'2:1': 'هذه الحروف المقطعة في أوائل السور للتنبيه على إعجاز القرآن.'},
        );
        await tafsirService.getAyahTafsir('ar.muyassar', 2, 1);
        await appState.initialize(skipAssetLoad: true);
        await appState.refreshDownloadedTafsirs();
      });

      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: appState,
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Builder(
                  builder: (ctx) => Center(
                    child: GestureDetector(
                      onLongPress: () => showTafsirBottomSheet(
                        ctx,
                        appState,
                        surah: surah,
                        ayah: surah.ayahs.first,
                      ),
                      child: const Text('الآية 1'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPress(find.text('الآية 1'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('تفسير سورة البقرة • الآية 1'), findsOneWidget);
      expect(
        find.text('هذه الحروف المقطعة في أوائل السور للتنبيه على إعجاز القرآن.'),
        findsOneWidget,
      );

      final prevRect = tester.getRect(find.text('السابقة'));
      final nextRect = tester.getRect(find.text('التالية'));
      final bookmarkRect =
          tester.getRect(find.byTooltip('علامة وملاحظة'));
      final shareRect =
          tester.getRect(find.byTooltip('مشاركة كبطاقة'));
      final copyRect =
          tester.getRect(find.byTooltip('نسخ التفسير'));

      // All 5 controls sit within the 360px screen width and on the same row.
      expect(prevRect.right, lessThanOrEqualTo(360.0));
      expect(prevRect.left, greaterThanOrEqualTo(0.0));
      expect(nextRect.right, lessThanOrEqualTo(360.0));
      expect(nextRect.left, greaterThanOrEqualTo(0.0));
      expect((prevRect.center.dy - nextRect.center.dy).abs(), lessThan(4.0));
      expect((prevRect.center.dy - bookmarkRect.center.dy).abs(), lessThan(4.0));
      expect((prevRect.center.dy - shareRect.center.dy).abs(), lessThan(4.0));
      expect((prevRect.center.dy - copyRect.center.dy).abs(), lessThan(4.0));

      // Both the ayah card and tafsir text sit inside the same SingleChildScrollView.
      final ayahScroll = find.ancestor(
        of: find.textContaining('﴿1﴾'),
        matching: find.byType(SingleChildScrollView),
      );
      final tafsirScroll = find.ancestor(
        of: find.text('هذه الحروف المقطعة في أوائل السور للتنبيه على إعجاز القرآن.'),
        matching: find.byType(SingleChildScrollView),
      );
      expect(ayahScroll, findsOneWidget);
      expect(tafsirScroll, findsOneWidget);
    });

    test('VoiceCalibrationService computes adaptive threshold, clamps PCM16 gain, and adapts substitutions', () async {
      final profile = VoiceCalibrationService.computeCalibrationFromSamples(
        noiseRmsSamples: const [0.002, 0.003, 0.0025],
        speechRmsSamples: const [0.03, 0.04, 0.035],
      );
      expect(profile.isCalibrated, isTrue);
      expect(profile.adaptiveRmsThreshold, greaterThanOrEqualTo(0.004));
      expect(profile.adaptiveRmsThreshold, lessThanOrEqualTo(0.025));
      expect(profile.gainFactor, greaterThan(1.5));

      // Verify Int16 clamping on gain
      final pcm = Uint8List(4);
      final bd = ByteData.sublistView(pcm);
      bd.setInt16(0, 20000, Endian.little);
      bd.setInt16(2, -20000, Endian.little);
      final boosted = VoiceCalibrationService.applyGainPcm16(pcm, 2.5);
      final boostedData = ByteData.sublistView(boosted);
      expect(boostedData.getInt16(0, Endian.little), 32767);
      expect(boostedData.getInt16(2, Endian.little), -32768);

      final analysis = VoiceCalibrationService.analyzeCalibrationTranscript(
        'كل هو الله احد',
      );
      expect(analysis.substitutions['كل'], 'قل');
      expect(
        VoiceCalibrationService.applySubstitutions('كل هو', analysis.substitutions),
        'قل هو',
      );

      SharedPreferences.setMockInitialValues({});
      final repo = QuranRepository();
      repo.loadFromMemory(surahs: const [], reciters: const []);
      final appState = AppState(repository: repo);
      await appState.initialize(skipAssetLoad: true);
      await appState.saveVoiceProfile(profile);
      expect(appState.voiceProfile.isCalibrated, isTrue);
      await appState.resetVoiceCalibration();
      expect(appState.voiceProfile.isCalibrated, isFalse);
    });

    test('RecitationAligner advances activeAyahIndex across page boundary', () {
      const ayahs = [
        Ayah(
          numberInSurah: 5,
          globalNumber: 12,
          text: 'أولئك على هدى من ربهم',
          juz: 1,
          page: 2,
        ),
        Ayah(
          numberInSurah: 6,
          globalNumber: 13,
          text: 'إن الذين كفروا سواء عليهم',
          juz: 1,
          page: 3,
        ),
      ];
      final res = RecitationAligner.alignAcrossAyahs(
        ayahTexts: ayahs.map((a) => a.text).toList(),
        startAyahIndex: 0,
        spokenText: 'أولئك على هدى من ربهم إن الذين',
      );
      expect(res.activeAyahIndex, 1);
      expect(ayahs[res.activeAyahIndex].page, 3);
    });

    test('RecitationAligner ignores non-spoken pause marks and symbols between words', () {
      const ayahWithMarks =
          'ذَٰلِكَ ۘ الْكِتَابُ ۚ لَا رَيْبَ ۛ فِيهِ ۖ هُدًى ۗ لِّلْمُتَّقِينَ ۞ ۩ *';
      final aligned = RecitationAligner.align(
        expectedUthmaniText: ayahWithMarks,
        spokenText: 'ذلك الكتاب لا ريب فيه هدى للمتقين',
      );
      expect(aligned.length, ArabicNormalizer.splitWords(ayahWithMarks).length);
      expect(
        aligned.where((w) => w.status == WordMatchStatus.wrong || w.status == WordMatchStatus.missed),
        isEmpty,
      );
      expect(
        aligned.every((w) => w.status == WordMatchStatus.correct),
        isTrue,
      );
    });
  });

  group('Smart Features Pack (Defaults, Bookmarks, Tajweed, Backup, Analytics)', () {
    test('New user starts with zeroed stats and no accuracy data', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState(repository: QuranRepository());
      await state.initialize(skipAssetLoad: true);

      expect(state.currentStreak, 0);
      expect(state.bestStreak, 0);
      expect(state.todayMinutes, 0);
      expect(state.weeklyAyahsCount, 0);
      expect(state.totalMinutes, 0);
      expect(state.activeDaysCount, 0);
      expect(state.correctWordsCount, 0);
      expect(state.totalAttemptedWords, 0);
      expect(state.dailyActivityMinutes, isEmpty);
      expect(state.hasAccuracyData, isFalse);
      expect(state.accuracyPercent, 0.0);
    });

    test('BookmarkItem supports backward-compatible JSON and categories/notes', () {
      final legacyJson = {
        'surahId': 18,
        'surahName': 'سورة الكهف',
        'ayahNumber': 10,
        'page': 294,
        'createdAt': DateTime(2026, 1, 1).toIso8601String(),
      };
      final legacy = BookmarkItem.fromJson(legacyJson);
      expect(legacy.category, BookmarkCategory.wird);
      expect(legacy.note, isNull);

      final rich = legacy.copyWith(
        category: BookmarkCategory.tadabbur,
        note: 'دعاء الفتية في الكهف',
      );
      final roundTrip = BookmarkItem.fromJson(rich.toJson());
      expect(roundTrip.category, BookmarkCategory.tadabbur);
      expect(roundTrip.note, 'دعاء الفتية في الكهف');
    });

    test('TajweedColorizer preserves exact input text and highlights rules', () {
      const sample = 'إِنَّا أَعْطَيْنَاكَ الْكَوْثَرَ ۚ وَمِنْ شَرِّ غَاسِقٍ إِذَا وَقَبَ';
      final hafsSegments =
          TajweedColorizer.analyze(sample, riwayah: QuranRiwayah.hafs);
      expect(hafsSegments.map((s) => s.text).join(), sample);
      expect(hafsSegments.any((s) => s.rule == TajweedRule.ghunnah), isTrue);
      expect(hafsSegments.any((s) => s.rule == TajweedRule.ikhfaIqlab), isTrue);

      const badal = 'ءَامَنُوا';
      final warshSegments =
          TajweedColorizer.analyze(badal, riwayah: QuranRiwayah.warsh);
      expect(warshSegments.map((s) => s.text).join(), badal);
      expect(warshSegments.any((s) => s.rule == TajweedRule.madd), isTrue);
    });

    test('BackupService export/import round-trip preserves state and excludes API key', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState(repository: QuranRepository());
      await state.initialize(skipAssetLoad: true);

      await state.setGroqApiKey('secret-key-should-not-export');
      await state.setTajweedEnabled(true);
      await state.updateReminderSettings(
        const ReminderSettings(dailyEnabled: true, dailyHour: 21, dailyMinute: 15),
        requestPermissionIfEnabling: false,
      );
      const surah = Surah(
        id: 1,
        name: 'سورة الفاتحة',
        englishName: 'Al-Fatihah',
        revelationType: 'meccan',
        startPage: 1,
        ayahs: [
          Ayah(numberInSurah: 1, globalNumber: 1, text: 'بسم الله', juz: 1, page: 1),
        ],
      );
      await state.saveBookmark(
        surah: surah,
        ayah: surah.ayahs.first,
        category: BookmarkCategory.hifz,
        note: 'ملاحظة للاختبار',
      );
      await state.recordRecitationSession(
        correctWords: 8,
        totalWords: 10,
        minutesSpent: 5,
        newMistakes: [
          MistakeRecord(
            id: 'm1',
            surahId: 1,
            surahName: 'سورة الفاتحة',
            ayahNumber: 1,
            expectedWord: 'الرحمن',
            type: MistakeType.wrongWord,
            createdAt: DateTime(2026, 12, 28),
          ),
        ],
      );

      final exported = state.exportBackupJson();
      expect(exported.contains('secret-key-should-not-export'), isFalse);

      final preview = BackupService.parseAndValidate(exported);
      expect(preview.bookmarksCount, 1);
      expect(preview.mistakesCount, 1);
      expect(preview.activeDaysCount, 1);

      final restored = AppState(repository: QuranRepository());
      await restored.initialize(skipAssetLoad: true);
      await restored.importBackupJson(exported, syncNotifications: false);

      expect(restored.tajweedEnabled, isTrue);
      expect(restored.reminderSettings.dailyEnabled, isTrue);
      expect(restored.reminderSettings.dailyHour, 21);
      expect(restored.bookmarks.single.category, BookmarkCategory.hifz);
      expect(restored.bookmarks.single.note, 'ملاحظة للاختبار');
      expect(restored.correctWordsCount, 8);
      expect(restored.totalAttemptedWords, 10);
      expect(restored.weeklyAccuracyHistory, isNotEmpty);
      expect(restored.topMistakeSurahs.single.surahId, 1);
      expect(restored.topMistakeSurahs.single.count, 1);
      expect(restored.topMistakeSurahs.single.topAyahNumber, 1);

      expect(
        () => BackupService.parseAndValidate('{"app":"other"}'),
        throwsFormatException,
      );
    });

    test('AppUpdateService.parseGitHubReleaseJson selects APK and compares versions', () {
      final releasePayload = {
        'tag_name': 'v1.0.19+20',
        'draft': false,
        'body': 'Smart reminders and Tajweed coloring',
        'assets': [
          {
            'name': 'checksums.txt',
            'browser_download_url': 'https://example.com/checksums.txt',
            'size': 120,
          },
          {
            'name': 'quran-ai-release.apk',
            'browser_download_url':
                'https://github.com/packfear/quran-ai/releases/download/v1.0.19+20/quran-ai-release.apk',
            'size': 52428800,
          },
        ],
      };

      final newer = AppUpdateService.parseGitHubReleaseJson(
        releasePayload,
        currentVersionRaw: '1.0.18+19',
      );
      expect(newer, isNotNull);
      expect(newer!.tagName, 'v1.0.19+20');
      expect(newer.displayVersion, '1.0.19+20');
      expect(newer.assetSizeBytes, 52428800);
      expect(newer.releaseNotes, 'Smart reminders and Tajweed coloring');
      expect(newer.downloadUrl, contains('quran-ai-release.apk'));

      expect(
        AppUpdateService.parseGitHubReleaseJson(
          releasePayload,
          currentVersionRaw: '1.0.19+20',
        ),
        isNull,
      );

      expect(
        AppUpdateService.parseGitHubReleaseJson(
          {
            'tag_name': 'v2.0.0+1',
            'draft': false,
            'assets': const [],
          },
          currentVersionRaw: '1.0.18+19',
        ),
        isNull,
      );
    });

    test('SmartGoal tracks range (from/to) and resumes from last stopped ayah', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState(repository: QuranRepository());
      await state.initialize(skipAssetLoad: true);

      await state.addSmartGoal(
        title: 'قراءة سورة الكهف',
        category: SmartGoalCategory.read,
        frequency: SmartGoalFrequency.friday,
        targetSurahId: 18,
        startAyah: 10,
        endAyah: 20,
      );

      final created = state.smartGoals.first;
      expect(created.targetAyahCount, 11);
      expect(created.rangeLabel, 'من آية 10 إلى 20');
      expect(created.matchesAyahInRange(18, 9), isFalse);
      expect(created.matchesAyahInRange(18, 10), isTrue);
      expect(created.matchesAyahInRange(18, 20), isTrue);
      expect(created.matchesAyahInRange(18, 21), isFalse);

      // Ayah outside range does not update progress/resume.
      await state.updateLastRead(surahId: 18, ayahNumber: 5, page: 293);
      expect(state.smartGoals.first.resumePosition(DateTime.now()), isNull);

      // Reading ayah 10 and 15 records exact resume position.
      await state.updateLastRead(surahId: 18, ayahNumber: 15, page: 294);
      final resume = state.smartGoals.first.resumePosition(DateTime.now());
      expect(resume?.surahId, 18);
      expect(resume?.ayahNumber, 15);

      // Going back to already-visited ayah 10 updates resume to 10.
      await state.updateLastRead(surahId: 18, ayahNumber: 10, page: 294);
      final resumeBack = state.smartGoals.first.resumePosition(DateTime.now());
      expect(resumeBack?.ayahNumber, 10);

      // JSON round-trip preserves range and last stopped position.
      final roundTrip = SmartGoal.fromJson(state.smartGoals.first.toJson());
      expect(roundTrip.startAyah, 10);
      expect(roundTrip.endAyah, 20);
      expect(roundTrip.lastSurahId, 18);
      expect(roundTrip.lastAyahNumber, 10);

      // Next week returns null so reading starts fresh at startAyah.
      final nextWeek = DateTime.now().add(const Duration(days: 8));
      expect(roundTrip.resumePosition(nextWeek), isNull);

      // Legacy goal without lastAyahNumber falls back to max completed ayah.
      final legacyNow = DateTime.now();
      final legacyGoal = SmartGoal(
        id: 'legacy',
        title: 'سورة الكهف كل جمعة',
        category: SmartGoalCategory.read,
        frequency: SmartGoalFrequency.friday,
        targetSurahId: 18,
        targetAyahCount: 110,
        completedAyahKeys: const {'18:1', '18:10', '18:4'},
        progressPeriodKey:
            SmartGoal.periodKeyFor(SmartGoalFrequency.friday, legacyNow),
        createdAt: legacyNow,
      );
      expect(legacyGoal.resumePosition(legacyNow)?.surahId, 18);
      expect(legacyGoal.resumePosition(legacyNow)?.ayahNumber, 10);
    });

    testWidgets('QuranAiApp opens directly on MainShell without SplashScreen',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final appState = AppState(repository: QuranRepository());
      await appState.initialize(skipAssetLoad: true);

      await tester.pumpWidget(QuranAiApp(appState: appState));
      await tester.pumpAndSettle();

      expect(find.text('Quran AI'), findsOneWidget);
      expect(find.text('الرئيسية'), findsOneWidget);
    });

    testWidgets('GoalPlanPreview calculates 302 sessions and AddGoalScreen saves goal',
        (tester) async {
      final preview = GoalPlanPreview.calculate(
        rangeMode: GoalRangeMode.quran,
        portionUnit: GoalPortionUnit.page,
        portionAmount: 2,
        frequency: SmartGoalFrequency.daily,
        intervalCount: 1,
        startDate: DateTime(2026, 12, 28),
      );
      expect(preview.totalSessions, 302);
      expect(preview.portionSummary, 'صفحتان / يوم');
      expect(preview.sessions.first.description, 'صفحة 1 – 2');

      SharedPreferences.setMockInitialValues({});
      final appState = AppState(repository: QuranRepository());
      await appState.initialize(skipAssetLoad: true);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: appState,
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: const AddGoalScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ورد جديد'), findsOneWidget);
      expect(find.text('حدد نيتك'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('302 جلسة'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('302 جلسة'), findsOneWidget);
      expect(find.text('صفحتان / يوم'), findsOneWidget);
      expect(find.text('اعرض الخطة المخصصة'), findsOneWidget);

      final confirmBtn = find.text('أكّد');
      await tester.scrollUntilVisible(
        confirmBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      expect(appState.smartGoals, isNotEmpty);
      expect(appState.smartGoals.first.portionAmount, 2);
      expect(appState.smartGoals.first.portionUnit, GoalPortionUnit.page);
      expect(appState.smartGoals.first.rangeMode, GoalRangeMode.quran);
    });

    test('GoalSessionsHelper builds real sessions and advances on manual completion', () {
      final repo = QuranRepository();
      repo.loadFromMemory(
        surahs: const [
          Surah(
            id: 1,
            name: 'سورة الفاتحة',
            englishName: 'Al-Fatihah',
            revelationType: 'meccan',
            startPage: 1,
            ayahs: [
              Ayah(
                numberInSurah: 1,
                globalNumber: 1,
                text: 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
                juz: 1,
                page: 1,
              ),
              Ayah(
                numberInSurah: 2,
                globalNumber: 2,
                text: 'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَٰلَمِينَ',
                juz: 1,
                page: 1,
              ),
            ],
          ),
          Surah(
            id: 2,
            name: 'سورة البقرة',
            englishName: 'Al-Baqarah',
            revelationType: 'medinan',
            startPage: 2,
            ayahs: [
              Ayah(
                numberInSurah: 1,
                globalNumber: 8,
                text: 'الم',
                juz: 1,
                page: 2,
              ),
              Ayah(
                numberInSurah: 2,
                globalNumber: 9,
                text: 'ذَٰلِكَ ٱلْكِتَٰبُ لَا رَيْبَ فِيهِ',
                juz: 1,
                page: 3,
              ),
            ],
          ),
        ],
        reciters: const [],
      );

      final now = DateTime(2026, 12, 29);
      final goal = SmartGoal(
        id: 'g-khatma',
        title: 'ختمة',
        category: SmartGoalCategory.read,
        frequency: SmartGoalFrequency.daily,
        rangeMode: GoalRangeMode.quran,
        portionUnit: GoalPortionUnit.page,
        portionAmount: 1,
        targetAyahCount: 4,
        startDate: now,
        createdAt: now,
      );

      final sessions = GoalSessionsHelper.buildSessions(
        goal: goal,
        repository: repo,
        now: now,
      );
      expect(sessions.length, 3);
      expect(sessions[0].title, 'الفاتحة 1 - 2');
      expect(sessions[0].pageRangeLabel, 'ص 1');
      expect(sessions[0].isCurrent, isTrue);
      expect(sessions[1].title, 'البقرة 1');
      expect(sessions[1].pageRangeLabel, 'ص 2');
      expect(sessions[2].title, 'البقرة 2');

      expect(GoalSessionsHelper.toArabicDigits(131), '١٣١');

      final updated = goal.copyWith(manuallyCompletedSessions: {1});
      final afterComplete = GoalSessionsHelper.buildSessions(
        goal: updated,
        repository: repo,
        now: now,
      );
      expect(afterComplete[0].isCompleted, isTrue);
      expect(afterComplete[0].isCurrent, isFalse);
      expect(afterComplete[1].isCurrent, isTrue);

      final roundTrip = SmartGoal.fromJson(updated.toJson());
      expect(roundTrip.manuallyCompletedSessions, {1});
    });

    testWidgets(
      'Home goal card opens GoalDetailScreen (non-clickable تابع) and Show All opens GoalSessionsScreen',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = QuranRepository();
        repo.loadFromMemory(
          surahs: const [
            Surah(
              id: 1,
              name: 'سورة الفاتحة',
              englishName: 'Al-Fatihah',
              revelationType: 'meccan',
              startPage: 1,
              ayahs: [
                Ayah(
                  numberInSurah: 1,
                  globalNumber: 1,
                  text: 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
                  juz: 1,
                  page: 1,
                ),
              ],
            ),
            Surah(
              id: 2,
              name: 'سورة البقرة',
              englishName: 'Al-Baqarah',
              revelationType: 'medinan',
              startPage: 2,
              ayahs: [
                Ayah(
                  numberInSurah: 1,
                  globalNumber: 8,
                  text: 'الم',
                  juz: 1,
                  page: 2,
                ),
                Ayah(
                  numberInSurah: 2,
                  globalNumber: 9,
                  text: 'ذَٰلِكَ ٱلْكِتَٰبُ لَا رَيْبَ فِيهِ هُدًى لِّلْمُتَّقِينَ',
                  juz: 1,
                  page: 3,
                ),
              ],
            ),
          ],
          reciters: const [],
        );

        final appState = AppState(repository: repo);
        await appState.initialize(skipAssetLoad: true);
        appState.smartGoals.clear();
        await appState.saveSmartGoal(
          SmartGoal(
            id: 'goal-test-detail',
            title: 'ختمة',
            category: SmartGoalCategory.read,
            frequency: SmartGoalFrequency.daily,
            rangeMode: GoalRangeMode.quran,
            portionUnit: GoalPortionUnit.page,
            portionAmount: 1,
            targetAyahCount: 3,
            startDate: DateTime(2026, 12, 15, 18, 5),
            createdAt: DateTime(2026, 12, 15, 18, 5),
          ),
        );

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: appState,
            child: MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: HomeScreen(onNavigateTab: (_) {}),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Scroll to the goal card and verify 'تابع' is NOT a TextButton.
        final followFinder = find.text('تابع');
        await tester.scrollUntilVisible(
          followFinder,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.ancestor(of: followFinder, matching: find.byType(TextButton)),
          findsNothing,
        );

        // Tapping 'تابع' taps the whole card -> opens GoalDetailScreen (not ReaderScreen).
        await tester.tap(followFinder);
        await tester.pumpAndSettle();
        expect(find.byType(GoalDetailScreen), findsOneWidget);
        expect(find.text('تفاصيل الهدف'), findsOneWidget);
        expect(find.text('مواصلة الجلسة'), findsOneWidget);
        expect(find.text('التالي'), findsOneWidget);
        expect(find.text('الفاتحة 1'), findsOneWidget);

        // Swipe left to manually complete session 1.
        await tester.drag(find.byType(Dismissible), const Offset(-500, 0));
        await tester.pumpAndSettle();
        expect(appState.smartGoals.first.manuallyCompletedSessions, {1});
        expect(find.text('البقرة 1'), findsOneWidget);

        // Scroll to verify "ختمات" section exists below.
        await tester.scrollUntilVisible(
          find.text('ختمات'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('ختمات'), findsOneWidget);

        // Tap "إظهار الكل" -> opens GoalSessionsScreen (upcoming only).
        await tester.tap(find.text('إظهار الكل').first);
        await tester.pumpAndSettle();
        expect(find.byType(GoalSessionsScreen), findsOneWidget);
        expect(find.text('التالي'), findsOneWidget);
        expect(find.text('مواصلة الجلسة'), findsOneWidget);
      },
    );

    testWidgets(
      'HomeScreen shows all smart goals and tapping second goal opens its GoalDetailScreen',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = QuranRepository();
        repo.loadFromMemory(
          surahs: const [
            Surah(
              id: 1,
              name: 'سورة الفاتحة',
              englishName: 'Al-Fatihah',
              revelationType: 'meccan',
              startPage: 1,
              ayahs: [
                Ayah(
                  numberInSurah: 1,
                  globalNumber: 1,
                  text: 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
                  juz: 1,
                  page: 1,
                ),
              ],
            ),
            Surah(
              id: 18,
              name: 'سورة الكهف',
              englishName: 'Al-Kahf',
              revelationType: 'meccan',
              startPage: 293,
              ayahs: [
                Ayah(
                  numberInSurah: 1,
                  globalNumber: 2141,
                  text: 'ٱلْحَمْدُ لِلَّهِ ٱلَّذِيٓ أَنزَلَ عَلَىٰ عَبْدِهِ ٱلْكِتَٰبَ',
                  juz: 15,
                  page: 293,
                ),
              ],
            ),
          ],
          reciters: const [],
        );

        final appState = AppState(repository: repo);
        await appState.initialize(skipAssetLoad: true);
        final now = DateTime(2026, 12, 29, 10, 0);
        await appState.saveSmartGoal(
          SmartGoal(
            id: 'goal-1',
            title: 'ختمة القرآن',
            category: SmartGoalCategory.read,
            frequency: SmartGoalFrequency.daily,
            rangeMode: GoalRangeMode.quran,
            portionUnit: GoalPortionUnit.page,
            portionAmount: 1,
            targetAyahCount: 2,
            startDate: now,
            createdAt: now,
          ),
        );
        await appState.saveSmartGoal(
          SmartGoal(
            id: 'goal-2',
            title: 'سورة الكهف الجمعة',
            category: SmartGoalCategory.read,
            frequency: SmartGoalFrequency.friday,
            rangeMode: GoalRangeMode.surah,
            targetSurahId: 18,
            portionUnit: GoalPortionUnit.surah,
            portionAmount: 1,
            targetAyahCount: 1,
            startDate: now,
            createdAt: now,
          ),
        );

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: appState,
            child: MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: HomeScreen(onNavigateTab: (_) {}),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final kahfFinder = find.textContaining('سورة الكهف الجمعة');
        final khatmaFinder = find.textContaining('ختمة القرآن');

        await tester.scrollUntilVisible(
          khatmaFinder,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(khatmaFinder);
        await tester.pumpAndSettle();
        expect(kahfFinder, findsOneWidget);
        expect(khatmaFinder, findsOneWidget);

        // Tap the second goal ('ختمة القرآن') -> opens its GoalDetailScreen.
        await tester.tap(khatmaFinder);
        await tester.pumpAndSettle();
        expect(find.byType(GoalDetailScreen), findsOneWidget);
        expect(find.text('ختمة القرآن'), findsOneWidget);
      },
    );

    testWidgets(
      'JourneyScreen opens GoalDetailScreen when tapping a goal',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = QuranRepository();
        repo.loadFromMemory(
          surahs: const [
            Surah(
              id: 18,
              name: 'سورة الكهف',
              englishName: 'Al-Kahf',
              revelationType: 'meccan',
              startPage: 293,
              ayahs: [
                Ayah(
                  numberInSurah: 1,
                  globalNumber: 2141,
                  text: 'ٱلْحَمْدُ لِلَّهِ ٱلَّذِيٓ أَنزَلَ عَلَىٰ عَبْدِهِ ٱلْكِتَٰبَ',
                  juz: 15,
                  page: 293,
                ),
              ],
            ),
          ],
          reciters: const [],
        );

        final appState = AppState(repository: repo);
        await appState.initialize(skipAssetLoad: true);
        final now = DateTime(2026, 12, 29, 10, 0);
        await appState.saveSmartGoal(
          SmartGoal(
            id: 'goal-journey',
            title: 'ورد الكهف',
            category: SmartGoalCategory.read,
            frequency: SmartGoalFrequency.friday,
            rangeMode: GoalRangeMode.surah,
            targetSurahId: 18,
            portionUnit: GoalPortionUnit.surah,
            portionAmount: 1,
            targetAyahCount: 1,
            startDate: now,
            createdAt: now,
          ),
        );

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: appState,
            child: const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: JourneyScreen(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final goalFinder = find.text('ورد الكهف');
        await tester.scrollUntilVisible(
          goalFinder,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(goalFinder);
        await tester.pumpAndSettle();

        expect(find.byType(GoalDetailScreen), findsOneWidget);
        expect(find.text('تفاصيل الهدف'), findsOneWidget);
        expect(find.text('ورد الكهف'), findsOneWidget);
      },
    );

    test(
      'TajweedColorizer.analyzeByWords detects cross-word Idgham past tanween carrier and Warsh combining hamza',
      () {
        const words = ['هُدًۭى', 'لِّلْمُتَّقِينَ'];
        final byWords = TajweedColorizer.analyzeByWords(
          words,
          riwayah: QuranRiwayah.hafs,
        );
        expect(byWords.length, 2);
        expect(
          byWords[0].any((seg) => seg.rule == TajweedRule.idgham),
          isTrue,
        );
        expect(
          TajweedRule.madd.color(isDark: true),
          isNot(TajweedRule.madd.color(isDark: false)),
        );

        // Warsh combining hamza above (\u0654) followed by madd letter
        final warshSegs = TajweedColorizer.analyze(
          'ا\u0654َامَنُوا',
          riwayah: QuranRiwayah.warsh,
        );
        expect(
          warshSegs.any((seg) => seg.rule == TajweedRule.madd),
          isTrue,
        );
      },
    );

    testWidgets(
      'ReaderScreen hides palette icon, syncs options sheet theme, and renders Tajweed colors in paper & cards modes',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        const surah = Surah(
          id: 2,
          name: 'سورة البقرة',
          englishName: 'Al-Baqarah',
          revelationType: 'medinan',
          startPage: 2,
          ayahs: [
            Ayah(
              numberInSurah: 1,
              globalNumber: 8,
              text: 'وَلَا ٱلضَّآلِّينَ هُدًۭى لِّلْمُتَّقِينَ',
              juz: 1,
              page: 2,
            ),
          ],
        );
        final repo = QuranRepository();
        repo.loadFromMemory(surahs: const [surah], reciters: const []);

        final appState = AppState(repository: repo);
        await appState.initialize(skipAssetLoad: true);
        await appState.setTajweedEnabled(true);
        await appState.setThemeMode(ThemeMode.dark);
        await appState.setMushafDisplayMode(MushafDisplayMode.cards);

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: appState,
            child: Consumer<AppState>(
              builder: (_, s, __) => MaterialApp(
                theme: AppTheme.lightTheme(),
                darkTheme: AppTheme.darkTheme(),
                themeMode: s.themeMode,
                home: const Directionality(
                  textDirection: TextDirection.rtl,
                  child: ReaderScreen(surah: surah),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Palette icon removed from ReaderScreen AppBar
        expect(find.byIcon(Icons.palette_outlined), findsNothing);

        // 2. Verify Tajweed colors render in active card (dark mode)
        bool hasTajweedColor(Color expected) {
          final richTexts = tester.widgetList<RichText>(find.byType(RichText));
          for (final rt in richTexts) {
            final root = rt.text;
            if (root is TextSpan) {
              var found = false;
              root.visitChildren((span) {
                if (span is TextSpan && span.style?.color == expected) {
                  found = true;
                  return false;
                }
                return true;
              });
              if (found) return true;
            }
          }
          return false;
        }

        expect(hasTajweedColor(TajweedRule.madd.color(isDark: true)), isTrue);
        expect(hasTajweedColor(TajweedRule.idgham.color(isDark: true)), isTrue);

        // 3. Open Mushaf options sheet and switch dark -> light inside modal
        await tester.tap(find.byTooltip('تبديل نمط المصحف والمحرك'));
        await tester.pumpAndSettle();
        expect(find.byType(Switch), findsNothing);
        expect(find.text('نهاري'), findsOneWidget);

        await tester.tap(find.text('نهاري'));
        await tester.pumpAndSettle();

        final heading = tester.widget<Text>(find.text('الرؤية'));
        expect(heading.style?.color, AppColors.textPrimary);
        expect(appState.themeMode, ThemeMode.light);

        // Switch to paper continuous mode and close sheet
        await tester.tap(find.text('مصحف ورقي متصل (جميع السور)'));
        await tester.pumpAndSettle();

        // 4. Verify Tajweed colors render in paper mode (light mode)
        expect(hasTajweedColor(TajweedRule.madd.color(isDark: false)), isTrue);
        expect(hasTajweedColor(TajweedRule.idgham.color(isDark: false)), isTrue);
      },
    );

    test(
      'AppUpdateService.downloadUpdateApk resumes via HTTP Range and preserves .part on failure',
      () async {
        final fullPayload = utf8.encode('0123456789ABCDEFGHIJ'); // 20 bytes
        final tempDir = await Directory.systemTemp.createTemp('quran_update_');
        addTearDown(() async {
          if (await tempDir.exists()) await tempDir.delete(recursive: true);
        });

        final info = AppUpdateInfo(
          tagName: 'v1.0.99+100',
          latestVersion: '1.0.99',
          latestBuildNumber: 100,
          downloadUrl: 'https://example.com/quran-ai-release.apk',
          releaseNotes: 'Resumable test',
          assetSizeBytes: fullPayload.length,
        );

        // JSON round-trip used across background isolate boundary
        final roundTrip = AppUpdateInfo.fromJson(info.toJson());
        expect(roundTrip.tagName, info.tagName);
        expect(roundTrip.assetSizeBytes, fullPayload.length);
        expect(
          AppUpdateService.parseTotalFromContentRange('bytes 10-19/20'),
          20,
        );

        String? capturedRangeHeader;
        var attempt = 0;
        final mockClient = MockClient.streaming((request, _) async {
          attempt++;
          capturedRangeHeader = request.headers['Range'];
          if (attempt == 1) {
            // Simulate dropping network after first 10 bytes
            return http.StreamedResponse(
              Stream<List<int>>.fromIterable([fullPayload.sublist(0, 10)]),
              200,
              contentLength: fullPayload.length,
              headers: {'content-type': 'application/vnd.android.package-archive'},
            );
          }
          // Second attempt must send Range: bytes=10- and receive 206 Partial Content
          return http.StreamedResponse(
            Stream<List<int>>.fromIterable([fullPayload.sublist(10)]),
            206,
            contentLength: 10,
            headers: {
              'content-type': 'application/vnd.android.package-archive',
              'content-range': 'bytes 10-19/20',
            },
          );
        });

        final service = AppUpdateService(client: mockClient);

        // Attempt 1 fails incomplete, preserving the 10-byte `.part` file
        await expectLater(
          service.downloadUpdateApk(info, overrideTempDir: tempDir),
          throwsException,
        );
        final partFile =
            File('${tempDir.path}/quran_ai_update_v1.0.99_100.apk.part');
        expect(await partFile.exists(), isTrue);
        expect(await partFile.length(), 10);

        // Attempt 2 sends Range: bytes=10- and completes cleanly
        final progressValues = <double>[];
        final apkPath = await service.downloadUpdateApk(
          info,
          overrideTempDir: tempDir,
          onProgress: (p, _, _) => progressValues.add(p),
        );
        expect(capturedRangeHeader, 'bytes=10-');
        expect(await partFile.exists(), isFalse);
        final apkBytes = await File(apkPath).readAsBytes();
        expect(utf8.decode(apkBytes), '0123456789ABCDEFGHIJ');
        expect(progressValues.last, 1.0);
      },
    );

    testWidgets(
      'Friday Kahf goal created on Thursday aligns to Friday in helper, preview, and GoalDetailScreen',
      (tester) async {
        final thursday = DateTime(2026, 12, 31, 19, 1);
        expect(thursday.weekday, DateTime.thursday);

        final aligned = GoalSessionsHelper.alignStartDateForFrequency(
          thursday,
          SmartGoalFrequency.friday,
        );
        expect(aligned.weekday, DateTime.friday);
        expect(aligned.year, 2027);
        expect(aligned.month, 1);
        expect(aligned.day, 1);

        // Already Friday stays Friday
        expect(
          GoalSessionsHelper.alignStartDateForFrequency(
            aligned,
            SmartGoalFrequency.friday,
          ),
          aligned,
        );

        final preview = GoalPlanPreview.calculate(
          rangeMode: GoalRangeMode.surah,
          portionUnit: GoalPortionUnit.surah,
          portionAmount: 1,
          frequency: SmartGoalFrequency.friday,
          intervalCount: 1,
          startDate: thursday,
          totalUnitsInRange: 110,
        );
        expect(preview.estimatedEndDate.weekday, DateTime.friday);
        expect(preview.sessions.first.date.weekday, DateTime.friday);

        SharedPreferences.setMockInitialValues({});
        const kahfSurah = Surah(
          id: 18,
          name: 'سورة الكهف',
          englishName: 'Al-Kahf',
          revelationType: 'meccan',
          startPage: 293,
          ayahs: [
            Ayah(
              numberInSurah: 1,
              globalNumber: 2141,
              text: 'ٱلْحَمْدُ لِلَّهِ ٱلَّذِيٓ أَنزَلَ عَلَىٰ عَبْدِهِ ٱلْكِتَٰبَ',
              juz: 15,
              page: 293,
            ),
          ],
        );
        final repo = QuranRepository();
        repo.loadFromMemory(surahs: const [kahfSurah], reciters: const []);

        final appState = AppState(repository: repo);
        await appState.initialize(skipAssetLoad: true);
        appState.smartGoals.clear();
        await appState.saveSmartGoal(
          SmartGoal(
            id: 'kahf-thursday-created',
            title: 'سورة الكهف كل جمعة',
            category: SmartGoalCategory.read,
            frequency: SmartGoalFrequency.friday,
            rangeMode: GoalRangeMode.surah,
            portionUnit: GoalPortionUnit.surah,
            portionAmount: 1,
            targetSurahId: 18,
            targetAyahCount: 110,
            createdAt: thursday,
          ),
        );

        final sessions = GoalSessionsHelper.buildSessions(
          goal: appState.smartGoals.first,
          repository: repo,
          now: thursday,
        );
        expect(sessions.first.date.weekday, DateTime.friday);

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: appState,
            child: const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: GoalDetailScreen(goalId: 'kahf-thursday-created'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('الجمعة 1 يناير'), findsWidgets);
        expect(find.textContaining('الخميس 31 ديسمبر'), findsNothing);
      },
    );

    test('recordGoalProgressBatch tracks all AI-recited ayahs uniquely without skipped surahs', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = QuranRepository();
      repo.loadFromMemory(
        surahs: const [
          Surah(
            id: 1,
            name: 'سورة الفاتحة',
            englishName: 'Al-Fatihah',
            revelationType: 'meccan',
            startPage: 1,
            ayahs: [
              Ayah(numberInSurah: 1, globalNumber: 1, text: 'a', juz: 1, page: 1),
              Ayah(numberInSurah: 2, globalNumber: 2, text: 'b', juz: 1, page: 1),
            ],
          ),
          Surah(
            id: 2,
            name: 'سورة البقرة',
            englishName: 'Al-Baqarah',
            revelationType: 'medinan',
            startPage: 2,
            ayahs: [
              Ayah(numberInSurah: 1, globalNumber: 8, text: 'c', juz: 1, page: 2),
            ],
          ),
          Surah(
            id: 3,
            name: 'سورة آل عمران',
            englishName: 'Aal-Imran',
            revelationType: 'medinan',
            startPage: 50,
            ayahs: [
              Ayah(numberInSurah: 1, globalNumber: 294, text: 'd', juz: 3, page: 50),
              Ayah(numberInSurah: 2, globalNumber: 295, text: 'e', juz: 3, page: 50),
            ],
          ),
        ],
        reciters: const [],
      );
      final appState = AppState(repository: repo);
      await appState.initialize(skipAssetLoad: true);
      appState.smartGoals.clear();
      await appState.saveSmartGoal(
        SmartGoal(
          id: 'goal-batch',
          title: 'ورد عام',
          category: SmartGoalCategory.read,
          frequency: SmartGoalFrequency.daily,
          rangeMode: GoalRangeMode.quran,
          targetAyahCount: 10,
          createdAt: DateTime(2027, 1, 1),
        ),
      );

      await appState.recordGoalProgressBatch(const [
        (surahId: 1, ayahNumber: 1),
        (surahId: 1, ayahNumber: 2),
        (surahId: 1, ayahNumber: 2), // duplicate ignored
        (surahId: 3, ayahNumber: 1),
        (surahId: 3, ayahNumber: 2),
      ]);

      final g = appState.smartGoals.first;
      expect(g.completedAyahKeys, {'1:1', '1:2', '3:1', '3:2'});
      expect(g.completedAyahKeys.contains('2:1'), isFalse);
      expect(g.currentProgressCount(DateTime.now()), 4);
    });

    testWidgets(
      'Completing Friday Kahf hides it on Home until next Friday and Khatmat Show All opens GoalCompletionsScreen',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        const kahfSurah = Surah(
          id: 18,
          name: 'سورة الكهف',
          englishName: 'Al-Kahf',
          revelationType: 'meccan',
          startPage: 293,
          ayahs: [
            Ayah(
              numberInSurah: 1,
              globalNumber: 2141,
              text: 'ٱلْحَمْدُ لِلَّهِ',
              juz: 15,
              page: 293,
            ),
          ],
        );
        final repo = QuranRepository();
        repo.loadFromMemory(surahs: const [kahfSurah], reciters: const []);
        final appState = AppState(repository: repo);
        await appState.initialize(skipAssetLoad: true);
        appState.smartGoals.clear();

        final fri1 = DateTime(2027, 1, 1, 10, 0);
        final fri8 = DateTime(2027, 1, 8, 10, 0);
        await appState.saveSmartGoal(
          SmartGoal(
            id: 'kahf-recurring',
            title: 'سورة الكهف كل جمعة',
            category: SmartGoalCategory.read,
            frequency: SmartGoalFrequency.friday,
            rangeMode: GoalRangeMode.surah,
            portionUnit: GoalPortionUnit.surah,
            portionAmount: 1,
            targetSurahId: 18,
            targetAyahCount: 1,
            startDate: fri1,
            createdAt: fri1,
          ),
        );

        await appState.markGoalSessionCompleted(
          'kahf-recurring',
          1,
          completesGoalForPeriod: true,
          now: fri1,
        );
        final completedGoal = appState.smartGoals.first;
        expect(completedGoal.isCompletedForPeriod(fri1), isTrue);
        expect(completedGoal.isCompletedForPeriod(fri8), isFalse);
        expect(appState.completedGoalsForHistory.length, 1);

        // Open GoalCompletionsScreen directly and verify it shows the completed goal.
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: appState,
            child: const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: GoalCompletionsScreen(goalId: 'kahf-recurring'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('ختمات'), findsOneWidget);
        expect(find.text('الأهداف المكتملة'), findsOneWidget);
        expect(find.text('سورة الكهف كل جمعة'), findsOneWidget);
      },
    );

    test(
      'AppUpdateService.deleteDownloadedUpdateFiles removes both .part and .apk files',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('quran_del_');
        addTearDown(() async {
          if (await tempDir.exists()) await tempDir.delete(recursive: true);
        });
        const info = AppUpdateInfo(
          tagName: 'v1.0.99+100',
          latestVersion: '1.0.99',
          latestBuildNumber: 100,
          downloadUrl: 'https://example.com/quran-ai-release.apk',
          releaseNotes: 'Delete test',
          assetSizeBytes: 20,
        );
        final apkFile =
            File('${tempDir.path}/quran_ai_update_v1.0.99_100.apk');
        final partFile = File('${apkFile.path}.part');
        await apkFile.writeAsString('apk');
        await partFile.writeAsString('part');

        final service = AppUpdateService();
        await service.deleteDownloadedUpdateFiles(
          info,
          overrideTempDir: tempDir,
        );
        expect(await apkFile.exists(), isFalse);
        expect(await partFile.exists(), isFalse);
      },
    );

    testWidgets(
      'Update dialog shows Delete & Restart button when partial download exists and restarts download',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final fakeUpdate = _FakeUpdateService();
        final appState = AppState(
          repository: QuranRepository(),
          updateService: fakeUpdate,
        );
        await appState.initialize(skipAssetLoad: true);
        appState.availableUpdate = const AppUpdateInfo(
          tagName: 'v1.9.9+99',
          latestVersion: '1.9.9',
          latestBuildNumber: 99,
          downloadUrl: 'https://example.com/quran-ai-release.apk',
          releaseNotes: 'Partial resume test',
          assetSizeBytes: 100 * 1024 * 1024,
        );
        appState.updateReceivedBytes = 42 * 1024 * 1024;
        appState.updateTotalBytes = 100 * 1024 * 1024;
        appState.updateDownloadProgress = 0.42;

        await tester.pumpWidget(QuranAiApp(appState: appState, showSplash: false));
        await tester.pumpAndSettle();

        expect(find.text('استكمال التحميل'), findsOneWidget);
        expect(find.text('حذف والبدء من جديد'), findsOneWidget);
        expect(find.textContaining('42%'), findsOneWidget);

        await tester.tap(find.text('حذف والبدء من جديد'));
        await tester.pumpAndSettle();

        expect(fakeUpdate.deletedFiles, isTrue);
        expect(fakeUpdate.downloadStarted, isTrue);
        expect(appState.updateReceivedBytes, 0);
      },
    );

    testWidgets(
      'Session progress reflects resume position (49..93 at 77 = 29/45 = 64%) on both GoalDetailScreen and HomeScreen',
      (tester) async {
        final ayahs = List.generate(
          45,
          (i) => Ayah(
            numberInSurah: 49 + i,
            globalNumber: 56 + i,
            text: 'آية ${49 + i}',
            juz: 1,
            page: 8 + (i ~/ 7),
          ),
        );
        final surah = Surah(
          id: 2,
          name: 'سورة البقرة',
          englishName: 'Al-Baqarah',
          revelationType: 'medinan',
          startPage: 2,
          ayahs: ayahs,
        );
        final repo = QuranRepository();
        repo.loadFromMemory(surahs: [surah], reciters: const []);

        SharedPreferences.setMockInitialValues({});
        final appState = AppState(repository: repo);
        await appState.initialize(skipAssetLoad: true);
        appState.smartGoals.clear();

        final now = DateTime.now();
        final periodKey = SmartGoal.periodKeyFor(SmartGoalFrequency.daily, now);
        await appState.saveSmartGoal(
          SmartGoal(
            id: 'goal-baqarah',
            title: 'قراءة القرآن الكريم',
            category: SmartGoalCategory.read,
            frequency: SmartGoalFrequency.daily,
            rangeMode: GoalRangeMode.ayahRange,
            targetSurahId: 2,
            startAyah: 49,
            endAyah: 93,
            portionUnit: GoalPortionUnit.ayah,
            portionAmount: 45,
            targetAyahCount: 45,
            lastSurahId: 2,
            lastAyahNumber: 77,
            completedAyahKeys: const {'2:49', '2:56', '2:63', '2:70', '2:77'},
            progressPeriodKey: periodKey,
            createdAt: now,
          ),
        );

        final sessions = GoalSessionsHelper.buildSessions(
          goal: appState.smartGoals.first,
          repository: repo,
          now: now,
        );
        expect(sessions.first.totalCount, 45);
        expect(sessions.first.completedCount, 29);
        expect(sessions.first.progress, closeTo(29 / 45, 0.001));

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: appState,
            child: MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: HomeScreen(onNavigateTab: (_) {}),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('29/45 آية • 64%'), findsOneWidget);
        expect(find.textContaining('0/1 مكتمل • 64%'), findsOneWidget);
      },
    );

    testWidgets(
      'GoalDetailScreen swipe-left completion SnackBar auto-dismisses after 3 seconds',
      (tester) async {
        const surah = Surah(
          id: 1,
          name: 'سورة الفاتحة',
          englishName: 'Al-Fatihah',
          revelationType: 'meccan',
          startPage: 1,
          ayahs: [
            Ayah(
              numberInSurah: 1,
              globalNumber: 1,
              text: 'بِسْمِ اللَّهِ',
              juz: 1,
              page: 1,
            ),
          ],
        );
        final repo = QuranRepository();
        repo.loadFromMemory(surahs: const [surah], reciters: const []);
        SharedPreferences.setMockInitialValues({});
        final appState = AppState(repository: repo);
        await appState.initialize(skipAssetLoad: true);
        appState.smartGoals.clear();
        await appState.saveSmartGoal(
          SmartGoal(
            id: 'goal-snack',
            title: 'ورد الفاتحة',
            category: SmartGoalCategory.read,
            frequency: SmartGoalFrequency.daily,
            rangeMode: GoalRangeMode.surah,
            targetSurahId: 1,
            portionUnit: GoalPortionUnit.surah,
            portionAmount: 1,
            targetAyahCount: 1,
            createdAt: DateTime.now(),
          ),
        );

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: appState,
            child: const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: GoalDetailScreen(goalId: 'goal-snack'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final dismissible = find.byType(Dismissible);
        await tester.ensureVisible(dismissible);
        await tester.pumpAndSettle();
        await tester.drag(dismissible, const Offset(500, 0));
        await tester.pumpAndSettle();
        expect(appState.smartGoals.first.manuallyCompletedSessions, isNotEmpty);
        expect(find.byType(SnackBar), findsOneWidget);

        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        expect(find.byType(SnackBar), findsNothing);
      },
    );
  });
}

class _FakeUpdateService extends AppUpdateService {
  bool downloadStarted = false;
  bool deletedFiles = false;

  @override
  Future<void> deleteDownloadedUpdateFiles(
    AppUpdateInfo info, {
    Directory? overrideTempDir,
  }) async {
    deletedFiles = true;
  }

  @override
  Future<String> downloadAndInstallUpdate(
    AppUpdateInfo info, {
    void Function(double progress)? onProgress,
  }) async {
    downloadStarted = true;
    onProgress?.call(0.5);
    return '/tmp/fake_update.apk';
  }
}
