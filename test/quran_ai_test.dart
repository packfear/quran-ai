import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quran_ai/core/utils/arabic_normalizer.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/data/repositories/quran_repository.dart';
import 'package:quran_ai/data/services/hybrid_ai_service.dart';
import 'package:quran_ai/data/services/mutashabihat_service.dart';
import 'package:quran_ai/main.dart';
import 'package:quran_ai/state/app_state.dart';

void main() {
  group('ArabicNormalizer & RecitationAligner', () {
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
      // Skipped "لله"
      const spokenSkipped = 'الحمد رب العالمين';
      final skippedRes = RecitationAligner.align(
        expectedUthmaniText: expected,
        spokenText: spokenSkipped,
      );
      expect(skippedRes[1].status, WordMatchStatus.missed);
      expect(skippedRes[2].status, WordMatchStatus.correct);

      // Wrong word instead of "رب"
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
      // User starts with extra word "اعوذ" or skips "الرحيم" then recites Ayah 2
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

  group('HybridTarteelAiService', () {
    test('uses Tarteel Whisper router endpoint when token provided and falls back cleanly', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.toString(), HybridTarteelAiService.tarteelModelEndpoint);
        expect(request.headers['Authorization'], 'Bearer hf_test_token');
        return http.Response.bytes(
          utf8.encode(jsonEncode({'text': 'قل هو الله أحد'})),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = HybridTarteelAiService(client: mockClient);
      final res = await service.transcribeWithTarteelOrFallback(
        audioBytes: Uint8List.fromList([1, 2, 3, 4]),
        localTranscriptFallback: 'fallback',
        huggingFaceToken: 'hf_test_token',
        mode: AiEngineMode.hybridTarteel,
      );
      expect(res.usedTarteelCloud, isTrue);
      expect(res.text, 'قل هو الله أحد');

      final unauthorizedClient = MockClient(
        (_) async => http.Response('Unauthorized', 401),
      );
      final errService = HybridTarteelAiService(client: unauthorizedClient);
      final errRes = await errService.transcribeWithTarteelOrFallback(
        audioBytes: Uint8List.fromList([1, 2, 3, 4]),
        localTranscriptFallback: 'fallback',
        huggingFaceToken: 'hf_bad',
        mode: AiEngineMode.hybridTarteel,
      );
      expect(errRes.usedTarteelCloud, isFalse);
      expect(errRes.errorMessage, isNotNull);

      final offlineRes = await service.transcribeWithTarteelOrFallback(
        audioBytes: Uint8List.fromList([1, 2, 3, 4]),
        localTranscriptFallback: 'قل هو الله احد',
        mode: AiEngineMode.localOffline,
      );
      expect(offlineRes.usedTarteelCloud, isFalse);
      expect(offlineRes.text, 'قل هو الله احد');
    });
  });

  group('QuranAiApp Widget Smoke Test', () {
    testWidgets('renders 4 navigation tabs and core Arabic UI', (tester) async {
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
          ),
        ],
      );

      expect(repo.getAyahsForPage(2).length, 1);

      final appState = AppState(repository: repo);
      await appState.initialize(skipAssetLoad: true);

      expect(appState.mushafDisplayMode, MushafDisplayMode.cards);
      await appState.setMushafDisplayMode(MushafDisplayMode.paperContinuous);
      expect(appState.mushafDisplayMode, MushafDisplayMode.paperContinuous);
      await appState.setMushafDisplayMode(MushafDisplayMode.paperPaged);
      expect(appState.mushafDisplayMode, MushafDisplayMode.paperPaged);
      await appState.setMushafDisplayMode(MushafDisplayMode.cards);

      await tester.pumpWidget(QuranAiApp(appState: appState));
      await tester.pumpAndSettle();

      expect(find.text('Quran AI'), findsOneWidget);
      expect(find.text('واصل التلاوة'), findsOneWidget);
      expect(find.text('الرئيسية'), findsOneWidget);
      expect(find.text('المصحف'), findsOneWidget);
      expect(find.text('المراجعة'), findsOneWidget);
      expect(find.text('رحلتي'), findsOneWidget);

      // Navigate to Review tab
      await tester.tap(find.text('المراجعة'));
      await tester.pumpAndSettle();
      expect(find.text('لا توجد أخطاء بعد'), findsOneWidget);

      // Navigate to Journey tab
      await tester.tap(find.text('رحلتي'));
      await tester.pumpAndSettle();
      expect(find.text('السلسلة الحالية'), findsOneWidget);
    });
  });
}
