import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/core/utils/arabic_normalizer.dart';
import 'package:quran_ai/core/utils/tajweed_colorizer.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/data/services/audio_player_service.dart';
import 'package:quran_ai/data/services/groq_whisper_service.dart';
import 'package:quran_ai/data/services/voice_calibration_service.dart';
import 'package:quran_ai/data/services/whisper_quran_service.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/widgets/ayah_share_sheet.dart';
import 'package:quran_ai/ui/widgets/bookmark_note_sheet.dart';
import 'package:quran_ai/ui/widgets/reciters_sheet.dart';
import 'package:quran_ai/ui/widgets/tafsir_sheet.dart';

enum ReaderMode { read, reciteAi, hideMemorize, listen }

class ReaderScreen extends StatefulWidget {
  final Surah surah;
  final int initialAyahNumber;
  final ReaderMode initialMode;

  const ReaderScreen({
    super.key,
    required this.surah,
    this.initialAyahNumber = 1,
    this.initialMode = ReaderMode.read,
  });

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  late ReaderMode _mode;
  late Surah _activeSurah;
  late int _activeAyahIndex;
  late int _currentPageNumber;
  late PageController _pageController;
  final ItemScrollController _continuousScrollController =
      ItemScrollController();
  final ItemScrollController _cardsScrollController = ItemScrollController();
  final ItemPositionsListener _continuousPositionsListener =
      ItemPositionsListener.create();
  final GlobalKey _activeAyahKey = GlobalKey();
  Timer? _scrollSaveTimer;

  // Speech & Recording
  final SpeechToText _speech = SpeechToText();
  final AudioRecorder _recorder = AudioRecorder();
  TarteelChunkSession? _whisperSession;
  GroqChunkSession? _groqSession;
  StreamSubscription? _whisperPartialsSub;
  bool _speechAvailable = false;
  bool _isListening = false;
  bool _usingLocalSpeech = false;
  bool _usingTarteelWhisper = false;
  bool _usingGroqWhisper = false;
  bool _repeatMode = false;

  int _sessionStartAyahIndex = 0;
  int _completedCorrect = 0;
  int _completedWrong = 0;
  int _completedMissed = 0;
  int _sessionCorrect = 0;
  int _sessionWrong = 0;
  int _sessionMissed = 0;
  bool _turnCommitted = false;
  final Set<String> _sessionTouchedAyahKeys = {};
  final Set<String> _goalRecordedInSession = {};
  String _committedTranscript = '';
  String _liveTurnTranscript = '';
  String _aiSourceStatus = 'محرك ترتيل • جاهز';

  /// Word alignment results keyed by "surahId:ayahNumber"
  final Map<String, List<WordAlignmentResult>> _alignments = {};

  // Audio player
  final AudioPlayerService _audioService = AudioPlayerService();
  bool _isPlayingAudio = false;

  String _cleanAyahText(int surahId, Ayah ayah) {
    final state = context.read<AppState>();
    var text = state.repository
        .getAyahText(surahId, ayah, state.riwayah)
        .replaceAll('\uFEFF', '')
        .trim();
    if (surahId != 1 && surahId != 9 && ayah.numberInSurah == 1) {
      const hafsBismillah = 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ';
      const warshBismillah = 'بِسْمِ اِ۬للَّهِ اِ۬لرَّحْمَٰنِ اِ۬لرَّحِيمِ';
      if (text.startsWith(hafsBismillah)) {
        text = text.substring(hafsBismillah.length).trim();
      } else if (text.startsWith(warshBismillah)) {
        text = text.substring(warshBismillah.length).trim();
      }
    }
    return text;
  }

  AppState? _appState;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _appState ??= context.read<AppState>();
  }

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _activeSurah = widget.surah;
    _activeAyahIndex =
        (widget.initialAyahNumber - 1).clamp(0, _activeSurah.ayahs.length - 1);
    final initialAyah = _activeSurah.ayahs[_activeAyahIndex];
    _currentPageNumber = initialAyah.page;
    _pageController =
        PageController(initialPage: (_currentPageNumber - 1).clamp(0, 603));

    _continuousPositionsListener.itemPositions
        .addListener(_onContinuousScrollPositionsChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = context.read<AppState>();
      _aiSourceStatus = state.recitationEngine == RecitationEngine.tarteelWhisper
          ? 'محرك ترتيل • جاهز'
          : 'المحرك المحلي • جاهز';
      state.updateLastRead(
        surahId: _activeSurah.id,
        ayahNumber: initialAyah.numberInSurah,
        page: initialAyah.page,
      );
      _scrollToActiveAyah();
      _initSpeech();
    });

    _audioService.currentIndexStream.listen((idx) {
      if (idx != null && mounted && idx < _activeSurah.ayahs.length) {
        final previousPage = _currentPageNumber;
        final previousAyah = _activeAyahIndex;
        final ayah = _activeSurah.ayahs[idx];
        setState(() {
          _activeAyahIndex = idx;
          _currentPageNumber = ayah.page;
        });
        final state = context.read<AppState>();
        state.updateLastRead(
          surahId: _activeSurah.id,
          ayahNumber: ayah.numberInSurah,
          page: ayah.page,
        );
        if (idx != previousAyah || ayah.page != previousPage) {
          _syncViewToCurrentPageAndAyah(
            state,
            pageChanged: ayah.page != previousPage,
          );
        }
      }
    });
    _audioService.playerStateStream.listen((ps) {
      if (!mounted) return;
      final isNowPlaying =
          ps.playing && ps.processingState != ProcessingState.completed;
      setState(() {
        _isPlayingAudio = isNowPlaying;
      });
      if (ps.processingState == ProcessingState.completed && !_repeatMode) {
        final state = context.read<AppState>();
        final isPaper =
            state.mushafDisplayMode == MushafDisplayMode.paperContinuous ||
                state.mushafDisplayMode == MushafDisplayMode.paperPaged;
        if (isPaper && _activeSurah.id < 114) {
          final nextSurah = state.repository.getSurah(_activeSurah.id + 1);
          if (nextSurah != null && nextSurah.ayahs.isNotEmpty) {
            final previousPage = _currentPageNumber;
            final firstAyah = nextSurah.ayahs.first;
            setState(() {
              _activeSurah = nextSurah;
              _activeAyahIndex = 0;
              _currentPageNumber = firstAyah.page;
            });
            state.updateLastRead(
              surahId: nextSurah.id,
              ayahNumber: firstAyah.numberInSurah,
              page: firstAyah.page,
            );
            _syncViewToCurrentPageAndAyah(
              state,
              pageChanged: firstAyah.page != previousPage,
            );
            _audioService.playSurahFromAyah(
              reciter: state.currentReciter,
              surah: nextSurah,
              startAyahIndex: 0,
            );
          }
        }
      }
    });
  }

  void _syncViewToCurrentPageAndAyah(
    AppState state, {
    required bool pageChanged,
  }) {
    final targetPageIdx = (_currentPageNumber - 1).clamp(0, 603);
    if (state.mushafDisplayMode == MushafDisplayMode.paperPaged &&
        _pageController.hasClients) {
      if (_pageController.page?.round() != targetPageIdx) {
        _pageController.animateToPage(
          targetPageIdx,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
    } else if (state.mushafDisplayMode == MushafDisplayMode.paperContinuous &&
        pageChanged &&
        _continuousScrollController.isAttached) {
      _continuousScrollController.scrollTo(
        index: targetPageIdx,
        duration: const Duration(milliseconds: 320),
        alignment: 0.05,
      );
    }
    _scrollToActiveAyah();
  }

  void _onContinuousScrollPositionsChanged() {
    if (_isListening || _isPlayingAudio) return;
    final positions = _continuousPositionsListener.itemPositions.value;
    if (positions.isEmpty) return;

    // Pick the topmost visible page item
    final visible = positions
        .where((p) => p.itemTrailingEdge > 0.15)
        .toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    if (visible.isEmpty) return;

    final topPage = visible.first.index + 1;
    if (topPage == _currentPageNumber) return;

    _scrollSaveTimer?.cancel();
    _scrollSaveTimer = Timer(const Duration(milliseconds: 250), () {
      if (!mounted || _isListening || _isPlayingAudio) return;
      final state = context.read<AppState>();
      final pageAyahs = state.repository.getAyahsForPage(topPage);
      if (pageAyahs.isEmpty) return;
      final first = pageAyahs.first;
      setState(() {
        _currentPageNumber = topPage;
        _activeSurah = first.surah;
        _activeAyahIndex =
            (first.ayah.numberInSurah - 1).clamp(0, first.surah.ayahs.length - 1);
      });
      state.updateLastRead(
        surahId: first.surah.id,
        ayahNumber: first.ayah.numberInSurah,
        page: topPage,
      );
    });
  }

  void _scrollToActiveAyah() {
    Future.delayed(const Duration(milliseconds: 90), () {
      if (!mounted) return;
      final state = context.read<AppState>();
      if (state.mushafDisplayMode == MushafDisplayMode.cards) {
        if (_cardsScrollController.isAttached &&
            _activeSurah.ayahs.isNotEmpty) {
          _cardsScrollController.scrollTo(
            index: _activeAyahIndex.clamp(0, _activeSurah.ayahs.length - 1),
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
            alignment: 0.15,
          );
        }
        return;
      }

      final ctx = _activeAyahKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          alignment: 0.2,
        );
      }
    });
  }

  String _appendChunkAvoidingOverlap(String existing, String chunk) {
    final cleanChunk = chunk.trim();
    if (cleanChunk.isEmpty) return existing;
    final cleanExisting = existing.trim();
    if (cleanExisting.isEmpty) return cleanChunk;

    final existingWords = cleanExisting.split(RegExp(r'\s+'));
    final chunkWords = cleanChunk.split(RegExp(r'\s+'));
    final maxOverlap =
        existingWords.length < 3 ? existingWords.length : 3;
    var overlap = 0;

    for (var k = maxOverlap; k >= 1; k--) {
      if (chunkWords.length < k) continue;
      var matches = true;
      for (var i = 0; i < k; i++) {
        final a = ArabicNormalizer.normalizeSpoken(
          existingWords[existingWords.length - k + i],
        );
        final b = ArabicNormalizer.normalizeSpoken(chunkWords[i]);
        if (a != b || a.isEmpty) {
          matches = false;
          break;
        }
      }
      if (matches) {
        overlap = k;
        break;
      }
    }

    final remaining = chunkWords.sublist(overlap);
    if (remaining.isEmpty) return cleanExisting;
    return '$cleanExisting ${remaining.join(' ')}';
  }

  Future<bool> _initSpeech() async {
    try {
      final available = await _speech.initialize(
        onStatus: (status) {
          if ((status == 'done' || status == 'notListening') &&
              mounted &&
              _isListening &&
              _usingLocalSpeech) {
            if (!_turnCommitted && _liveTurnTranscript.trim().isNotEmpty) {
              _turnCommitted = true;
              _committedTranscript =
                  '$_committedTranscript $_liveTurnTranscript'.trim();
              _liveTurnTranscript = '';
            }
            Future.delayed(const Duration(milliseconds: 120), () {
              if (mounted && _isListening && _usingLocalSpeech) {
                _listenLocalLoop();
              }
            });
          }
        },
        onError: (err) {
          if (mounted && _isListening && _usingLocalSpeech) {
            if (err.errorMsg == 'error_speech_timeout' ||
                err.errorMsg == 'error_no_match') {
              Future.delayed(const Duration(milliseconds: 200), () {
                if (mounted && _isListening && _usingLocalSpeech) {
                  _listenLocalLoop();
                }
              });
            } else {
              setState(() {
                _aiSourceStatus = 'تنبيه المحرك المحلي: ${err.errorMsg}';
                _isListening = false;
              });
            }
          }
        },
      );
      if (mounted) setState(() => _speechAvailable = available);
      return available;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    if (_activeSurah.ayahs.isNotEmpty) {
      final idx = _activeAyahIndex.clamp(0, _activeSurah.ayahs.length - 1);
      final stoppedAyah = _activeSurah.ayahs[idx];
      _appState?.commitRecentRead(
        surahId: _activeSurah.id,
        ayahNumber: stoppedAyah.numberInSurah,
        page: stoppedAyah.page,
      );
    }
    _scrollSaveTimer?.cancel();
    _continuousPositionsListener.itemPositions
        .removeListener(_onContinuousScrollPositionsChanged);
    _whisperPartialsSub?.cancel();
    _whisperSession?.stop();
    _groqSession?.stop();
    _pageController.dispose();
    _speech.stop();
    _recorder.dispose();
    _audioService.dispose();
    super.dispose();
  }

  Future<void> _toggleListening() async {
    if (_isListening) {
      await _stopRecitation();
    } else {
      await _startRecitation();
    }
  }

  Future<void> _startRecitation() async {
    final state = context.read<AppState>();
    final isTarteel =
        state.recitationEngine == RecitationEngine.tarteelWhisper;
    final isGroq = state.recitationEngine == RecitationEngine.groqWhisper;

    if (isTarteel && !state.whisperModelReady) {
      setState(() {
        _isListening = false;
        _aiSourceStatus =
            'يرجى تحميل نموذج ترتيل (${state.tarteelModelVariant.sizeLabel}) من الإعدادات أو التبديل لمحرك آخر';
      });
      return;
    }

    if (isGroq && state.groqApiKey.trim().isEmpty) {
      setState(() {
        _isListening = false;
        _aiSourceStatus =
            'يرجى إدخال مفتاح Groq API المجاني من الإعدادات أولاً';
      });
      return;
    }

    setState(() {
      _isListening = true;
      _sessionStartAyahIndex = _activeAyahIndex;
      _completedCorrect = 0;
      _completedWrong = 0;
      _completedMissed = 0;
      _sessionCorrect = 0;
      _sessionWrong = 0;
      _sessionMissed = 0;
      _turnCommitted = false;
      _sessionTouchedAyahKeys.clear();
      _goalRecordedInSession.clear();
      _committedTranscript = '';
      _liveTurnTranscript = '';
      _usingTarteelWhisper = isTarteel;
      _usingGroqWhisper = isGroq;
      _usingLocalSpeech = !isTarteel && !isGroq;
      _aiSourceStatus = isGroq
          ? 'Groq Whisper • جاري الاستماع...'
          : isTarteel
              ? 'محرك ترتيل • جاري الاستماع...'
              : 'المحرك المحلي • جاري الاستماع...';
    });

    _scrollToActiveAyah();

    if (isTarteel || isGroq) {
      try {
        final hasPerm = await _recorder.hasPermission();
        if (!hasPerm) {
          if (mounted) {
            setState(() {
              _isListening = false;
              _aiSourceStatus = 'يرجى منح صلاحية الميكروفون للتسميع';
            });
          }
          return;
        }
        final pcmStream = await _recorder.startStream(
          const RecordConfig(
            encoder: AudioEncoder.pcm16bits,
            sampleRate: 16000,
            numChannels: 1,
          ),
        );
        String promptBuilder() {
          final curIdx =
              _activeAyahIndex.clamp(0, _activeSurah.ayahs.length - 1);
          final nextIdx =
              (curIdx + 1).clamp(0, _activeSurah.ayahs.length - 1);
          final curText = _cleanAyahText(
            _activeSurah.id,
            _activeSurah.ayahs[curIdx],
          );
          if (nextIdx > curIdx) {
            final nextText = _cleanAyahText(
              _activeSurah.id,
              _activeSurah.ayahs[nextIdx],
            );
            return '$curText $nextText';
          }
          return curText;
        }

        final Stream<String> chunkStream;
        if (isGroq) {
          final session = await state.groqService.startChunkedSession(
            apiKey: state.groqApiKey,
            pcm16Stream: pcmStream,
            promptProvider: promptBuilder,
          );
          _groqSession = session;
          chunkStream = session.chunks;
        } else {
          final session = await state.whisperService.startChunkedSession(
            pcm16Stream: pcmStream,
            variant: state.tarteelModelVariant,
            promptProvider: promptBuilder,
            speechRmsThreshold: state.voiceProfile.adaptiveRmsThreshold,
            gainFactor: state.voiceProfile.gainFactor,
          );
          _whisperSession = session;
          chunkStream = session.chunks;
        }

        _whisperPartialsSub?.cancel();
        _whisperPartialsSub = chunkStream.listen(
          (chunkText) {
            if (!mounted || !_isListening) return;
            final adaptedChunk = VoiceCalibrationService.applySubstitutions(
              chunkText,
              state.voiceProfile.learnedSubstitutions,
            );
            final merged =
                _appendChunkAvoidingOverlap(_committedTranscript, adaptedChunk);
            if (merged.isEmpty) return;
            setState(() {
              _committedTranscript = merged;
            });
            _evaluateContinuousSession(merged, persistResult: false);
          },
          onError: (Object e) {
            if (!mounted) return;
            setState(() => _aiSourceStatus = 'تنبيه: $e');
          },
        );
      } catch (e) {
        if (mounted) {
          setState(() {
            _isListening = false;
            _aiSourceStatus = 'تعذّر تشغيل المحرك: $e';
          });
        }
      }
      return;
    }

    // Local Speech Engine
    if (!_speechAvailable) {
      await _initSpeech();
    }

    if (!_speechAvailable) {
      if (mounted) {
        setState(() {
          _isListening = false;
          _aiSourceStatus =
              'التعرّف الصوتي غير متاح على الجهاز — جرّب محرك ترتيل من الإعدادات';
        });
      }
      return;
    }

    await _listenLocalLoop();
  }

  Future<void> _listenLocalLoop() async {
    if (!mounted || !_isListening || !_usingLocalSpeech) return;
    _turnCommitted = false;
    _liveTurnTranscript = '';
    try {
      await _speech.listen(
        listenFor: const Duration(minutes: 5),
        pauseFor: const Duration(seconds: 10),
        listenOptions: SpeechListenOptions(
          localeId: 'ar-SA',
          partialResults: true,
        ),
        onResult: (res) {
          if (!mounted || !_isListening) return;
          final words = res.recognizedWords.trim();
          if (words.isEmpty) return;

          if (res.finalResult) {
            _turnCommitted = true;
            setState(() {
              _committedTranscript = '$_committedTranscript $words'.trim();
              _liveTurnTranscript = '';
            });
            _evaluateContinuousSession(_committedTranscript, persistResult: false);
          } else {
            setState(() {
              _liveTurnTranscript = words;
            });
            final combined = '$_committedTranscript $words'.trim();
            _evaluateContinuousSession(combined, persistResult: false);
          }
        },
      );
    } catch (_) {}
  }

  Future<void> _stopRecitation() async {
    if (!_isListening) return;
    setState(() {
      _isListening = false;
      if (_usingGroqWhisper) {
        _aiSourceStatus = 'Groq Whisper • جاري إنهاء التحقق...';
      } else if (_usingTarteelWhisper) {
        _aiSourceStatus = 'محرك ترتيل • جاري إنهاء التحقق...';
      }
    });

    if (_usingTarteelWhisper || _usingGroqWhisper) {
      final engineLabel = _usingGroqWhisper ? 'Groq Whisper' : 'محرك ترتيل';
      try {
        await _recorder.stop();
        await _whisperSession?.stop();
        await _groqSession?.stop();
        await _whisperPartialsSub?.cancel();
        _whisperSession = null;
        _groqSession = null;
        final finalText = _committedTranscript.trim();
        if (!mounted) return;
        setState(() {
          _aiSourceStatus =
              finalText.isNotEmpty || _sessionTouchedAyahKeys.isNotEmpty
                  ? '$engineLabel • تم التحقق'
                  : 'لم يتم التقاط صوت واضح، حاول مجدداً';
        });
        if (finalText.isNotEmpty || _sessionTouchedAyahKeys.isNotEmpty) {
          await _evaluateContinuousSession(finalText, persistResult: true);
        }
      } catch (e) {
        if (mounted) {
          setState(() => _aiSourceStatus = 'خطأ في $engineLabel: $e');
        }
      }
      return;
    }

    try {
      await _speech.stop();
    } catch (_) {}

    final finalText = '$_committedTranscript $_liveTurnTranscript'.trim();
    if (!mounted) return;
    setState(() {
      _committedTranscript = finalText;
      _liveTurnTranscript = '';
      _aiSourceStatus = finalText.isNotEmpty
          ? 'المحرك المحلي • تم التحقق'
          : 'لم يتم التقاط صوت واضح، حاول مجدداً';
    });
    if (finalText.isNotEmpty) {
      await _evaluateContinuousSession(finalText, persistResult: true);
    }
  }

  Future<void> _evaluateContinuousSession(
    String spokenText, {
    required bool persistResult,
  }) async {
    final state = context.read<AppState>();
    final ayahTexts = _activeSurah.ayahs
        .map((a) => _cleanAyahText(_activeSurah.id, a))
        .toList();
    final multi = RecitationAligner.alignAcrossAyahs(
      ayahTexts: ayahTexts,
      startAyahIndex: _sessionStartAyahIndex,
      spokenText: spokenText,
    );

    final previousActive = _activeAyahIndex;
    final newlyCompletedForGoals = <({int surahId, int ayahNumber})>[];
    final previousPage = _currentPageNumber;
    final previousSurahId = _activeSurah.id;
    setState(() {
      var activeWindowCorrect = 0;
      var activeWindowWrong = 0;
      var activeWindowMissed = 0;

      // Lock ayahs completed before multi.activeAyahIndex so we never re-align them
      for (var idx = _sessionStartAyahIndex;
          idx < multi.activeAyahIndex;
          idx++) {
        final res = multi.alignments[idx];
        if (res != null) {
          final ayah = _activeSurah.ayahs[idx];
          final key = '${_activeSurah.id}:${ayah.numberInSurah}';
          _alignments[key] = res;
          _sessionTouchedAyahKeys.add(key);
          if (_goalRecordedInSession.add(key)) {
            newlyCompletedForGoals.add(
              (surahId: _activeSurah.id, ayahNumber: ayah.numberInSurah),
            );
          }
          for (final item in res) {
            if (ArabicNormalizer.isNonSpokenMark(item.expectedWord)) continue;
            if (item.status == WordMatchStatus.correct) _completedCorrect++;
            if (item.status == WordMatchStatus.wrong) _completedWrong++;
            if (item.status == WordMatchStatus.missed) _completedMissed++;
          }
        }
      }

      multi.alignments.forEach((ayahIdx, res) {
        final ayah = _activeSurah.ayahs[ayahIdx];
        final key = '${_activeSurah.id}:${ayah.numberInSurah}';
        _alignments[key] = res;
        _sessionTouchedAyahKeys.add(key);
        final fullyAligned =
            res.isNotEmpty && res.every((w) => w.status != WordMatchStatus.pending);
        if (fullyAligned && _goalRecordedInSession.add(key)) {
          newlyCompletedForGoals.add(
            (surahId: _activeSurah.id, ayahNumber: ayah.numberInSurah),
          );
        }
        if (ayahIdx >= multi.activeAyahIndex) {
          for (final item in res) {
            if (ArabicNormalizer.isNonSpokenMark(item.expectedWord)) continue;
            if (item.status == WordMatchStatus.correct) activeWindowCorrect++;
            if (item.status == WordMatchStatus.wrong) activeWindowWrong++;
            if (item.status == WordMatchStatus.missed) activeWindowMissed++;
          }
        }
      });

      _sessionCorrect = _completedCorrect + activeWindowCorrect;
      _sessionWrong = _completedWrong + activeWindowWrong;
      _sessionMissed = _completedMissed + activeWindowMissed;

      // Monotonic advance: never jump backwards!
      if (multi.activeAyahIndex > _sessionStartAyahIndex) {
        _sessionStartAyahIndex = multi.activeAyahIndex;
        if (multi.consumedWordsBeforeActive > 0) {
          final committedWords = ArabicNormalizer.splitWords(
            ArabicNormalizer.normalizeSpoken(_committedTranscript),
          );
          if (multi.consumedWordsBeforeActive <= committedWords.length) {
            _committedTranscript = committedWords
                .sublist(multi.consumedWordsBeforeActive)
                .join(' ');
          }
        }
      }
      if (multi.activeAyahIndex > _activeAyahIndex) {
        _activeAyahIndex = multi.activeAyahIndex;
      }

      // If we finished the last ayah of this Surah in Paper Mushaf, advance to next Surah & Page!
      final lastIdx = _activeSurah.ayahs.length - 1;
      final lastAyah = _activeSurah.ayahs[lastIdx];
      final lastAlign = _alignments['${_activeSurah.id}:${lastAyah.numberInSurah}'];
      final finishedSurah = _activeAyahIndex == lastIdx &&
          lastAlign != null &&
          lastAlign.every((w) => w.status != WordMatchStatus.pending);
      final isPaper =
          state.mushafDisplayMode == MushafDisplayMode.paperContinuous ||
              state.mushafDisplayMode == MushafDisplayMode.paperPaged;
      if (finishedSurah && isPaper && _activeSurah.id < 114) {
        final nextSurah = state.repository.getSurah(_activeSurah.id + 1);
        if (nextSurah != null && nextSurah.ayahs.isNotEmpty) {
          _activeSurah = nextSurah;
          _activeAyahIndex = 0;
          _sessionStartAyahIndex = 0;
          _committedTranscript = '';
        }
      }

      _currentPageNumber = _activeSurah.ayahs[_activeAyahIndex].page;
    });

    if (newlyCompletedForGoals.isNotEmpty) {
      unawaited(state.recordGoalProgressBatch(newlyCompletedForGoals));
    }

    if (_activeAyahIndex != previousActive ||
        _currentPageNumber != previousPage ||
        _activeSurah.id != previousSurahId) {
      _syncViewToCurrentPageAndAyah(
        state,
        pageChanged: _currentPageNumber != previousPage,
      );
    }

    if (persistResult) {
      var correct = 0;
      var total = 0;
      final newMistakes = <MistakeRecord>[];
      final remainingForGoals = <({int surahId, int ayahNumber})>[];

      for (final key in _sessionTouchedAyahKeys) {
        final aligned = _alignments[key];
        if (aligned == null) continue;
        final parts = key.split(':');
        final sId = int.parse(parts[0]);
        final aNum = int.parse(parts[1]);
        final surahName = state.repository.getSurah(sId)?.name ?? _activeSurah.name;
        var ayahHadSpokenWord = false;

        for (final w in aligned) {
          if (w.status == WordMatchStatus.pending ||
              ArabicNormalizer.isNonSpokenMark(w.expectedWord)) {
            continue;
          }
          ayahHadSpokenWord = true;
          total++;
          if (w.status == WordMatchStatus.correct) {
            correct++;
          } else if (w.status == WordMatchStatus.wrong ||
              w.status == WordMatchStatus.missed) {
            newMistakes.add(
              MistakeRecord(
                id: '$key:${w.index}:${DateTime.now().millisecondsSinceEpoch}',
                surahId: sId,
                surahName: surahName,
                ayahNumber: aNum,
                expectedWord: w.expectedWord,
                spokenWord: w.spokenWord,
                type: w.status == WordMatchStatus.missed
                    ? MistakeType.missedWord
                    : MistakeType.wrongWord,
                createdAt: DateTime.now(),
              ),
            );
          }
        }

        if (ayahHadSpokenWord && _goalRecordedInSession.add(key)) {
          remainingForGoals.add((surahId: sId, ayahNumber: aNum));
        }
      }

      if (remainingForGoals.isNotEmpty) {
        await state.recordGoalProgressBatch(remainingForGoals);
      }

      if (total > 0) {
        await state.recordRecitationSession(
          correctWords: correct,
          totalWords: total,
          newMistakes: newMistakes,
          ayahsCompleted: _sessionTouchedAyahKeys.length,
        );
      }
    }
  }

  void _showSimulationDialog() {
    final nextIdx =
        (_activeAyahIndex + 1).clamp(0, _activeSurah.ayahs.length - 1);
    final sample = nextIdx > _activeAyahIndex
        ? '${_cleanAyahText(_activeSurah.id, _activeSurah.ayahs[_activeAyahIndex])} ${_cleanAyahText(_activeSurah.id, _activeSurah.ayahs[nextIdx])}'
        : _cleanAyahText(_activeSurah.id, _activeSurah.ayahs[_activeAyahIndex]);
    final controller = TextEditingController(
      text: ArabicNormalizer.normalize(sample),
    );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('تجربة التسميع المستمر'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'جرّب تلاوة آيتين متتاليتين أو احذف/بدّل كلمة لاختبار التلوين الأصفر والأحمر:',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'اكتب التلاوة...'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final text = controller.text;
              Navigator.pop(ctx);
              setState(() {
                _sessionStartAyahIndex = _activeAyahIndex;
                _committedTranscript = text;
                _aiSourceStatus = 'محاكاة مطابقة قرآنية (Levenshtein DP)';
              });
              _evaluateContinuousSession(text, persistResult: true);
            },
            child: const Text('تحقق من التلاوة'),
          ),
        ],
      ),
    );
  }

  String _toArabicIndicDigits(int number) {
    const digits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    return number
        .toString()
        .split('')
        .map((c) => digits[int.parse(c)])
        .join();
  }

  void _showMushafOptionsSheet(BuildContext context, AppState state) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (modalCtx) {
        return Consumer<AppState>(
          builder: (ctx, watched, _) {
            final brightness = watched.themeMode == ThemeMode.system
                ? MediaQuery.platformBrightnessOf(ctx)
                : (watched.themeMode == ThemeMode.dark
                    ? Brightness.dark
                    : Brightness.light);
            AppColors.syncBrightness(brightness);

            final currentMode = watched.mushafDisplayMode;
            final currentEngine = watched.recitationEngine;
            final currentFontSize = watched.quranFontSize;

            return Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                  Text(
                    'نمط عرض المصحف والمحرك',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _MushafOptionTile(
                    title: 'بطاقات الآيات',
                    subtitle: 'عرض كل آية في بطاقة مستقلة',
                    icon: Icons.view_agenda_outlined,
                    selected: currentMode == MushafDisplayMode.cards,
                    onTap: () {
                      watched.setMushafDisplayMode(MushafDisplayMode.cards);
                      Navigator.pop(ctx);
                      _scrollToActiveAyah();
                    },
                  ),
                  const SizedBox(height: 8),
                  _MushafOptionTile(
                    title: 'مصحف ورقي متصل (جميع السور)',
                    subtitle: 'كل السور 1–114 متصلة مع فواصل السور والصفحات',
                    icon: Icons.menu_book_rounded,
                    selected: currentMode == MushafDisplayMode.paperContinuous,
                    onTap: () {
                      watched.setMushafDisplayMode(
                          MushafDisplayMode.paperContinuous);
                      Navigator.pop(ctx);
                    },
                  ),
                  const SizedBox(height: 8),
                  _MushafOptionTile(
                    title: 'مصحف ورقي (كل صفحة على حدة)',
                    subtitle: 'تصفّح صفحات المصحف الورقي صفحةً بصفحة (1–604)',
                    icon: Icons.auto_stories_rounded,
                    selected: currentMode == MushafDisplayMode.paperPaged,
                    onTap: () {
                      watched
                          .setMushafDisplayMode(MushafDisplayMode.paperPaged);
                      Navigator.pop(ctx);
                      final targetPage = (_currentPageNumber - 1).clamp(0, 603);
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (_pageController.hasClients) {
                          _pageController.jumpToPage(targetPage);
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'الرؤية',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child: Text('نهاري', style: TextStyle(fontSize: 12)),
                          ),
                          selected: watched.themeMode == ThemeMode.light,
                          selectedColor: AppColors.mint,
                          backgroundColor: AppColors.surfaceElevated,
                          side: BorderSide(
                            color: watched.themeMode == ThemeMode.light
                                ? AppColors.mint
                                : AppColors.border,
                          ),
                          checkmarkColor: AppColors.background,
                          labelStyle: TextStyle(
                            color: watched.themeMode == ThemeMode.light
                                ? AppColors.background
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                          onSelected: (_) =>
                              watched.setThemeMode(ThemeMode.light),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child: Text('ليلي', style: TextStyle(fontSize: 12)),
                          ),
                          selected: watched.themeMode == ThemeMode.dark,
                          selectedColor: AppColors.mint,
                          backgroundColor: AppColors.surfaceElevated,
                          side: BorderSide(
                            color: watched.themeMode == ThemeMode.dark
                                ? AppColors.mint
                                : AppColors.border,
                          ),
                          checkmarkColor: AppColors.background,
                          labelStyle: TextStyle(
                            color: watched.themeMode == ThemeMode.dark
                                ? AppColors.background
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                          onSelected: (_) =>
                              watched.setThemeMode(ThemeMode.dark),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child:
                                Text('النظام', style: TextStyle(fontSize: 12)),
                          ),
                          selected: watched.themeMode == ThemeMode.system,
                          selectedColor: AppColors.mint,
                          backgroundColor: AppColors.surfaceElevated,
                          side: BorderSide(
                            color: watched.themeMode == ThemeMode.system
                                ? AppColors.mint
                                : AppColors.border,
                          ),
                          checkmarkColor: AppColors.background,
                          labelStyle: TextStyle(
                            color: watched.themeMode == ThemeMode.system
                                ? AppColors.background
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                          onSelected: (_) =>
                              watched.setThemeMode(ThemeMode.system),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'الرواية',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(child: Text('حفص عن عاصم')),
                          selected: watched.riwayah == QuranRiwayah.hafs,
                          selectedColor: AppColors.mint,
                          backgroundColor: AppColors.surfaceElevated,
                          side: BorderSide(
                            color: watched.riwayah == QuranRiwayah.hafs
                                ? AppColors.mint
                                : AppColors.border,
                          ),
                          checkmarkColor: AppColors.background,
                          labelStyle: TextStyle(
                            color: watched.riwayah == QuranRiwayah.hafs
                                ? AppColors.background
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                          onSelected: (_) =>
                              watched.setRiwayah(QuranRiwayah.hafs),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(child: Text('ورش عن نافع')),
                          selected: watched.riwayah == QuranRiwayah.warsh,
                          selectedColor: AppColors.mint,
                          backgroundColor: AppColors.surfaceElevated,
                          side: BorderSide(
                            color: watched.riwayah == QuranRiwayah.warsh
                                ? AppColors.mint
                                : AppColors.border,
                          ),
                          checkmarkColor: AppColors.background,
                          labelStyle: TextStyle(
                            color: watched.riwayah == QuranRiwayah.warsh
                                ? AppColors.background
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                          onSelected: (_) =>
                              watched.setRiwayah(QuranRiwayah.warsh),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'محرك التسميع',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child: Text('Groq (أونلاين)',
                                style: TextStyle(fontSize: 12)),
                          ),
                          selected:
                              currentEngine == RecitationEngine.groqWhisper,
                          selectedColor: AppColors.mint,
                          backgroundColor: AppColors.surfaceElevated,
                          side: BorderSide(
                            color:
                                currentEngine == RecitationEngine.groqWhisper
                                    ? AppColors.mint
                                    : AppColors.border,
                          ),
                          checkmarkColor: AppColors.background,
                          labelStyle: TextStyle(
                            color: currentEngine == RecitationEngine.groqWhisper
                                ? AppColors.background
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                          onSelected: (_) => watched.setRecitationEngine(
                              RecitationEngine.groqWhisper),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child: Text('ترتيل (محلي)',
                                style: TextStyle(fontSize: 12)),
                          ),
                          selected:
                              currentEngine == RecitationEngine.tarteelWhisper,
                          selectedColor: AppColors.mint,
                          backgroundColor: AppColors.surfaceElevated,
                          side: BorderSide(
                            color: currentEngine ==
                                    RecitationEngine.tarteelWhisper
                                ? AppColors.mint
                                : AppColors.border,
                          ),
                          checkmarkColor: AppColors.background,
                          labelStyle: TextStyle(
                            color: currentEngine ==
                                    RecitationEngine.tarteelWhisper
                                ? AppColors.background
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                          onSelected: (_) => watched.setRecitationEngine(
                              RecitationEngine.tarteelWhisper),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child: Text('أندرويد',
                                style: TextStyle(fontSize: 12)),
                          ),
                          selected:
                              currentEngine == RecitationEngine.localSpeech,
                          selectedColor: AppColors.mint,
                          backgroundColor: AppColors.surfaceElevated,
                          side: BorderSide(
                            color:
                                currentEngine == RecitationEngine.localSpeech
                                    ? AppColors.mint
                                    : AppColors.border,
                          ),
                          checkmarkColor: AppColors.background,
                          labelStyle: TextStyle(
                            color: currentEngine == RecitationEngine.localSpeech
                                ? AppColors.background
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                          onSelected: (_) => watched.setRecitationEngine(
                              RecitationEngine.localSpeech),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'حجم الخط',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        '${currentFontSize.round()}',
                        style: TextStyle(
                          color: AppColors.mint,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: currentFontSize,
                    min: 18,
                    max: 36,
                    divisions: 9,
                    activeColor: AppColors.mint,
                    inactiveColor: AppColors.surfaceElevated,
                    onChanged: (v) => watched.updateSettings(fontSize: v),
                  ),
                ],
              ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    AppColors.syncBrightness(Theme.of(context).brightness);
    final state = context.watch<AppState>();
    final reciter = state.currentReciter;
    final activeAyah = _activeSurah.ayahs[_activeAyahIndex];
    final isPaper = state.mushafDisplayMode != MushafDisplayMode.cards;
    final isActiveBookmarked =
        state.isBookmarked(_activeSurah.id, activeAyah.numberInSurah);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _activeSurah.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              'الجزء ${activeAyah.juz} • الصفحة $_currentPageNumber',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () => _showMushafOptionsSheet(context, state),
            icon: const Icon(Icons.menu_book_rounded),
            tooltip: 'تبديل نمط المصحف والمحرك',
          ),
          IconButton(
            onPressed: () => showBookmarkNoteSheet(
              context,
              state,
              surah: _activeSurah,
              ayah: activeAyah,
            ),
            icon: Icon(
              isActiveBookmarked
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              color: isActiveBookmarked
                  ? bookmarkCategoryColor(
                      state
                              .getBookmark(
                                _activeSurah.id,
                                activeAyah.numberInSurah,
                              )
                              ?.category ??
                          BookmarkCategory.wird,
                    )
                  : null,
            ),
            tooltip: 'علامة وملاحظة',
          ),
          IconButton(
            onPressed: _showSimulationDialog,
            icon: const Icon(Icons.auto_fix_high_rounded),
            tooltip: 'تجربة التسميع بدون ميكروفون',
          ),
        ],
      ),
      body: switch (state.mushafDisplayMode) {
        MushafDisplayMode.cards => _buildCardsMushafBody(context, state, reciter),
        MushafDisplayMode.paperContinuous =>
          _buildAllSurahsContinuousPaperBody(context, state),
        MushafDisplayMode.paperPaged => _buildPagedPaperBody(context, state),
      },
      bottomNavigationBar: isPaper
          ? _buildFloatingPaperBottomBar(context, state, reciter)
          : _buildBottomActionBar(context, state, reciter),
    );
  }

  /// Continuous Paper Mushaf displaying ALL 114 Surahs (Pages 1..604)
  /// with Surah dividers, Page dividers, and instant jump to last-read page.
  Widget _buildAllSurahsContinuousPaperBody(
    BuildContext context,
    AppState state,
  ) {
    final hideUnrevealed = _mode == ReaderMode.hideMemorize;
    final initialIdx = (_currentPageNumber - 1).clamp(0, 603);

    return ScrollablePositionedList.builder(
      itemScrollController: _continuousScrollController,
      itemPositionsListener: _continuousPositionsListener,
      initialScrollIndex: initialIdx,
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
      itemCount: 604,
      itemBuilder: (context, pageIdx) {
        final pageNumber = pageIdx + 1;
        final items = state.repository.getAyahsForPage(pageNumber);
        if (items.isEmpty) {
          return const SizedBox.shrink();
        }

        // Group consecutive ayahs on this page by Surah
        final segments = <List<dynamic>>[];
        for (final item in items) {
          if (segments.isEmpty ||
              segments.last.first.surah.id != item.surah.id) {
            segments.add([item]);
          } else {
            segments.last.add(item);
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PageDividerBanner(
              pageNumber: pageNumber,
              juzNumber: items.first.ayah.juz,
            ),
            for (final seg in segments) ...[
              if (seg.first.ayah.numberInSurah == 1) ...[
                if (pageNumber > 1) const SizedBox(height: 10),
                _SurahHeaderBanner(surah: seg.first.surah as Surah),
                if (seg.first.surah.id != 1 && seg.first.surah.id != 9) ...[
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
                      textAlign: TextAlign.center,
                      style: AppTheme.quranTextStyle(
                          fontSize: state.quranFontSize + 1),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
              ],
              RichText(
                textAlign: TextAlign.justify,
                textDirection: TextDirection.rtl,
                text: TextSpan(
                  children: [
                    for (final item in seg)
                      ..._buildPaperAyahSpans(
                        state: state,
                        surah: item.surah as Surah,
                        indexInSurah: (item.ayah as Ayah).numberInSurah - 1,
                        ayah: item.ayah as Ayah,
                        hideUnrevealed: hideUnrevealed,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }

  /// Page-by-Page Paper Mushaf (604 pages, horizontal swipe like physical Mushaf).
  Widget _buildPagedPaperBody(BuildContext context, AppState state) {
    final hideUnrevealed = _mode == ReaderMode.hideMemorize;

    return PageView.builder(
      controller: _pageController,
      itemCount: 604,
      onPageChanged: (pageIdx) {
        final newPage = pageIdx + 1;
        final pageAyahs = state.repository.getAyahsForPage(newPage);
        if (pageAyahs.isNotEmpty) {
          final first = pageAyahs.first;
          setState(() {
            _currentPageNumber = newPage;
            _activeSurah = first.surah;
            _activeAyahIndex = (first.ayah.numberInSurah - 1)
                .clamp(0, first.surah.ayahs.length - 1);
          });
          state.updateLastRead(
            surahId: first.surah.id,
            ayahNumber: first.ayah.numberInSurah,
            page: newPage,
          );
        }
      },
      itemBuilder: (context, pageIdx) {
        final pageNumber = pageIdx + 1;
        final items = state.repository.getAyahsForPage(pageNumber);

        if (items.isEmpty) {
          return Center(
            child: Text(
              'لا توجد آيات في هذه الصفحة',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          );
        }

        final segments = <List<dynamic>>[];
        for (final item in items) {
          if (segments.isEmpty ||
              segments.last.first.surah.id != item.surah.id) {
            segments.add([item]);
          } else {
            segments.last.add(item);
          }
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PageDividerBanner(
                pageNumber: pageNumber,
                juzNumber: items.first.ayah.juz,
              ),
              for (final seg in segments) ...[
                if (seg.first.ayah.numberInSurah == 1) ...[
                  const SizedBox(height: 8),
                  _SurahHeaderBanner(surah: seg.first.surah as Surah),
                  if (seg.first.surah.id != 1 && seg.first.surah.id != 9) ...[
                    const SizedBox(height: 12),
                    Center(
                      child: Text(
                        'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
                        textAlign: TextAlign.center,
                        style: AppTheme.quranTextStyle(
                            fontSize: state.quranFontSize + 1),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                ],
                RichText(
                  textAlign: TextAlign.justify,
                  textDirection: TextDirection.rtl,
                  text: TextSpan(
                    children: [
                      for (final item in seg)
                        ..._buildPaperAyahSpans(
                          state: state,
                          surah: item.surah as Surah,
                          indexInSurah: (item.ayah as Ayah).numberInSurah - 1,
                          ayah: item.ayah as Ayah,
                          hideUnrevealed: hideUnrevealed,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        );
      },
    );
  }

  List<InlineSpan> _buildPaperAyahSpans({
    required AppState state,
    required Surah surah,
    required int indexInSurah,
    required Ayah ayah,
    required bool hideUnrevealed,
  }) {
    final isActive =
        surah.id == _activeSurah.id && indexInSurah == _activeAyahIndex;
    final alignment = _alignments['${surah.id}:${ayah.numberInSurah}'];
    final words = ArabicNormalizer.splitWords(_cleanAyahText(surah.id, ayah));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tajweedWords = state.tajweedEnabled
        ? TajweedColorizer.analyzeByWords(words, riwayah: state.riwayah)
        : null;

    final tapRecognizer = TapGestureRecognizer()
      ..onTap = () {
        setState(() {
          _activeSurah = surah;
          _activeAyahIndex = indexInSurah;
          _currentPageNumber = ayah.page;
        });
        state.updateLastRead(
          surahId: surah.id,
          ayahNumber: ayah.numberInSurah,
          page: ayah.page,
        );
      };

    final spans = <InlineSpan>[
      if (isActive)
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: SizedBox(key: _activeAyahKey, width: 0, height: 1),
        ),
    ];
    int? nextWordIndex;
    if (isActive && (_isListening || alignment != null)) {
      if (alignment == null) {
        nextWordIndex = 0;
      } else {
        for (var k = 0; k < alignment.length; k++) {
          if (alignment[k].status == WordMatchStatus.pending) {
            nextWordIndex = k;
            break;
          }
        }
      }
    }

    for (var wIdx = 0; wIdx < words.length; wIdx++) {
      final wordResult =
          alignment != null && wIdx < alignment.length ? alignment[wIdx] : null;

      final styleResult = _resolveWordVisuals(
        word: words[wIdx],
        wordResult: wordResult,
        isActiveAyah: isActive,
        isNextWord: nextWordIndex == wIdx,
        hideUnrevealed: hideUnrevealed,
      );

      final baseWordStyle = AppTheme.quranTextStyle(
        fontSize: state.quranFontSize,
        color: styleResult.color,
      ).copyWith(backgroundColor: styleResult.bgColor);

      if (tajweedWords != null &&
          wIdx < tajweedWords.length &&
          wordResult == null &&
          !styleResult.isHidden &&
          nextWordIndex != wIdx) {
        final tajweedSpans = TajweedColorizer.spansFromSegments(
          tajweedWords[wIdx],
          baseStyle: baseWordStyle,
          isDark: isDark,
          suffix: ' ',
        );
        for (final s in tajweedSpans) {
          spans.add(
            TextSpan(
              text: s.text,
              recognizer: tapRecognizer,
              style: s.style,
            ),
          );
        }
      } else {
        spans.add(
          TextSpan(
            text: '${styleResult.displayText} ',
            recognizer: tapRecognizer,
            style: baseWordStyle,
          ),
        );
      }
    }

    spans.add(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            setState(() {
              _activeSurah = surah;
              _activeAyahIndex = indexInSurah;
              _currentPageNumber = ayah.page;
            });
            state.updateLastRead(
              surahId: surah.id,
              ayahNumber: ayah.numberInSurah,
              page: ayah.page,
            );
          },
          onLongPress: () => showTafsirBottomSheet(
            context,
            state,
            surah: surah,
            ayah: ayah,
          ),
          child: Text(
            ' ﴿${_toArabicIndicDigits(ayah.numberInSurah)}﴾  ',
            style: AppTheme.quranTextStyle(
              fontSize: state.quranFontSize - 2,
              color: isActive ? AppColors.gold : AppColors.mint,
            ),
          ),
        ),
      ),
    );
    return spans;
  }

  _WordVisual _resolveWordVisuals({
    required String word,
    required WordAlignmentResult? wordResult,
    required bool isActiveAyah,
    required bool isNextWord,
    required bool hideUnrevealed,
  }) {
    Color color = AppColors.textPrimary;
    Color? bgColor = isNextWord
        ? const Color(0xFF2B3E33)
        : (isActiveAyah ? AppColors.heroEmerald.withValues(alpha: 0.28) : null);
    var displayText = word;
    var isHidden = false;

    if (wordResult != null) {
      switch (wordResult.status) {
        case WordMatchStatus.correct:
          color = AppColors.mint;
          break;
        case WordMatchStatus.wrong:
          color = AppColors.warningYellow;
          bgColor = AppColors.warningYellowDim;
          break;
        case WordMatchStatus.missed:
          color = AppColors.error;
          bgColor = AppColors.errorDim;
          break;
        case WordMatchStatus.pending:
          if (hideUnrevealed) isHidden = true;
          break;
      }
    } else if (hideUnrevealed) {
      isHidden = true;
    }

    if (isHidden) {
      displayText = '••••';
      color = AppColors.textMuted;
    }

    return _WordVisual(
      displayText: displayText,
      color: color,
      bgColor: bgColor,
      isHidden: isHidden,
    );
  }

  Widget _buildFloatingPaperBottomBar(
    BuildContext context,
    AppState state,
    Reciter reciter,
  ) {
    if (_isListening) {
      final liveText =
          '$_committedTranscript $_liveTurnTranscript'.trim();
      return _LiveListeningBar(
        recognizedText: liveText,
        correctCount: _sessionCorrect,
        wrongCount: _sessionWrong,
        missedCount: _sessionMissed,
        onStop: _stopRecitation,
      );
    }

    final isHiddenMode = _mode == ReaderMode.hideMemorize;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_liveTurnTranscript.isNotEmpty ||
                _committedTranscript.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _aiSourceStatus,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.mint,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _PaperBarAction(
                    icon: _isPlayingAudio
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    label: _isPlayingAudio ? 'إيقاف' : 'استماع',
                    active: _isPlayingAudio,
                    onLongPress: () => showRecitersBottomSheet(context, state),
                    onTap: () {
                      if (_isPlayingAudio) {
                        _audioService.pause();
                      } else {
                        setState(() => _mode = ReaderMode.listen);
                        _audioService.playSurahFromAyah(
                          reciter: reciter,
                          surah: _activeSurah,
                          startAyahIndex: _activeAyahIndex,
                        );
                      }
                    },
                  ),
                  _PaperBarAction(
                    icon: Icons.repeat_rounded,
                    label: 'تكرار',
                    active: _repeatMode,
                    onTap: () => setState(() => _repeatMode = !_repeatMode),
                  ),
                  GestureDetector(
                    onTap: _toggleListening,
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isListening ? AppColors.error : AppColors.mint,
                      ),
                      child: Icon(
                        _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                        color: AppColors.background,
                        size: 28,
                      ),
                    ),
                  ),
                  _PaperBarAction(
                    icon: isHiddenMode
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                    label: 'إخفاء',
                    active: isHiddenMode,
                    onTap: () => setState(() {
                      _mode = isHiddenMode
                          ? ReaderMode.read
                          : ReaderMode.hideMemorize;
                    }),
                  ),
                  _PaperBarAction(
                    icon: Icons.text_fields_rounded,
                    label: 'الخط',
                    active: false,
                    onTap: () => _showMushafOptionsSheet(context, state),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardsMushafBody(
    BuildContext context,
    AppState state,
    Reciter reciter,
  ) {
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              _ModeChip(
                label: 'قراءة',
                icon: Icons.menu_book_rounded,
                selected: _mode == ReaderMode.read,
                onTap: () => setState(() => _mode = ReaderMode.read),
              ),
              const SizedBox(width: 8),
              _ModeChip(
                label: 'تسميع',
                icon: Icons.mic_rounded,
                selected: _mode == ReaderMode.reciteAi,
                onTap: () => setState(() => _mode = ReaderMode.reciteAi),
              ),
              const SizedBox(width: 8),
              _ModeChip(
                label: 'اختبار الحفظ',
                icon: Icons.visibility_off_rounded,
                selected: _mode == ReaderMode.hideMemorize,
                onTap: () => setState(() => _mode = ReaderMode.hideMemorize),
              ),
              const SizedBox(width: 8),
              _ModeChip(
                label: 'استماع',
                icon: Icons.headphones_rounded,
                selected: _mode == ReaderMode.listen,
                onLongPress: () => showRecitersBottomSheet(context, state),
                onTap: () => setState(() => _mode = ReaderMode.listen),
              ),
            ],
          ),
        ),
        Expanded(
          child: ScrollablePositionedList.builder(
            itemScrollController: _cardsScrollController,
            initialScrollIndex: _activeAyahIndex.clamp(
              0,
              (_activeSurah.ayahs.length - 1).clamp(0, 9999),
            ),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: _activeSurah.ayahs.length,
            itemBuilder: (context, index) {
              final ayah = _activeSurah.ayahs[index];
              final isActive = index == _activeAyahIndex;
              final isBookmarked =
                  state.isBookmarked(_activeSurah.id, ayah.numberInSurah);
              final alignment =
                  _alignments['${_activeSurah.id}:${ayah.numberInSurah}'];

              return GestureDetector(
                onTap: () {
                  setState(() {
                    _activeAyahIndex = index;
                    _currentPageNumber = ayah.page;
                  });
                  state.updateLastRead(
                    surahId: _activeSurah.id,
                    ayahNumber: ayah.numberInSurah,
                    page: ayah.page,
                  );
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isActive
                        ? AppColors.heroEmerald.withValues(alpha: 0.35)
                        : AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isActive ? AppColors.mint : AppColors.border,
                      width: isActive ? 1.4 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          GestureDetector(
                            onLongPress: () => showTafsirBottomSheet(
                              context,
                              state,
                              surah: _activeSurah,
                              ayah: ayah,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                'الآية ${ayah.numberInSurah}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.mint,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'مشاركة كبطاقة',
                                onPressed: () => showAyahShareSheet(
                                  context,
                                  state,
                                  surah: _activeSurah,
                                  ayah: ayah,
                                ),
                                icon: Icon(
                                  Icons.ios_share_rounded,
                                  color: AppColors.textMuted,
                                  size: 19,
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'علامة وملاحظة',
                                onPressed: () => showBookmarkNoteSheet(
                                  context,
                                  state,
                                  surah: _activeSurah,
                                  ayah: ayah,
                                ),
                                icon: Icon(
                                  isBookmarked
                                      ? Icons.bookmark_rounded
                                      : Icons.bookmark_border_rounded,
                                  color: isBookmarked
                                      ? bookmarkCategoryColor(
                                          state
                                                  .getBookmark(
                                                    _activeSurah.id,
                                                    ayah.numberInSurah,
                                                  )
                                                  ?.category ??
                                              BookmarkCategory.wird,
                                        )
                                      : AppColors.textMuted,
                                  size: 20,
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  setState(() => _activeAyahIndex = index);
                                  _audioService.playSurahFromAyah(
                                    reciter: reciter,
                                    surah: _activeSurah,
                                    startAyahIndex: index,
                                  );
                                },
                                icon: Icon(
                                  Icons.play_circle_outline_rounded,
                                  color: AppColors.gold,
                                  size: 22,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _buildAyahText(
                        surahId: _activeSurah.id,
                        ayah: ayah,
                        fontSize: state.quranFontSize,
                        alignment: alignment,
                        isActiveAyah: isActive,
                        hideUnrevealed: _mode == ReaderMode.hideMemorize,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildAyahText({
    required int surahId,
    required Ayah ayah,
    required double fontSize,
    required List<WordAlignmentResult>? alignment,
    required bool isActiveAyah,
    required bool hideUnrevealed,
  }) {
    final cleanText = _cleanAyahText(surahId, ayah);
    final appState = context.read<AppState>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Fast path for non-active, unaligned cards: single Text/RichText widget instead of 50+ Wrap children
    if (alignment == null && !hideUnrevealed && !isActiveAyah) {
      final baseStyle = AppTheme.quranTextStyle(fontSize: fontSize);
      if (appState.tajweedEnabled) {
        return Text.rich(
          TextSpan(
            children: TajweedColorizer.buildSpans(
              cleanText,
              riwayah: appState.riwayah,
              baseStyle: baseStyle,
              isDark: isDark,
            ),
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.right,
        );
      }
      return Text(
        cleanText,
        style: baseStyle,
      );
    }

    final words = ArabicNormalizer.splitWords(cleanText);
    final tajweedWords = appState.tajweedEnabled
        ? TajweedColorizer.analyzeByWords(words, riwayah: appState.riwayah)
        : null;
    int? nextWordIndex;
    if (isActiveAyah && (_isListening || alignment != null)) {
      if (alignment == null) {
        nextWordIndex = 0;
      } else {
        for (var k = 0; k < alignment.length; k++) {
          if (alignment[k].status == WordMatchStatus.pending) {
            nextWordIndex = k;
            break;
          }
        }
      }
    }

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: List.generate(words.length, (i) {
        final wordResult =
            alignment != null && i < alignment.length ? alignment[i] : null;
        final vis = _resolveWordVisuals(
          word: words[i],
          wordResult: wordResult,
          isActiveAyah: false,
          isNextWord: nextWordIndex == i,
          hideUnrevealed: hideUnrevealed,
        );

        if (vis.isHidden) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              vis.displayText,
              style: AppTheme.quranTextStyle(
                fontSize: fontSize,
                color: vis.color,
              ),
            ),
          );
        }

        final wordStyle =
            AppTheme.quranTextStyle(fontSize: fontSize, color: vis.color);
        final useTajweed = tajweedWords != null &&
            i < tajweedWords.length &&
            wordResult == null &&
            nextWordIndex != i;

        return Container(
          padding: vis.bgColor != null
              ? const EdgeInsets.symmetric(horizontal: 4, vertical: 1)
              : EdgeInsets.zero,
          decoration: vis.bgColor != null
              ? BoxDecoration(
                  color: vis.bgColor,
                  borderRadius: BorderRadius.circular(6),
                )
              : null,
          child: useTajweed
              ? Text.rich(
                  TextSpan(
                    children: TajweedColorizer.spansFromSegments(
                      tajweedWords[i],
                      baseStyle: wordStyle,
                      isDark: isDark,
                    ),
                  ),
                  textDirection: TextDirection.rtl,
                )
              : Text(
                  vis.displayText,
                  style: wordStyle,
                ),
        );
      }),
    );
  }

  Widget _buildBottomActionBar(
    BuildContext context,
    AppState state,
    Reciter reciter,
  ) {
    if (_isListening) {
      final liveText =
          '$_committedTranscript $_liveTurnTranscript'.trim();
      return _LiveListeningBar(
        recognizedText: liveText,
        correctCount: _sessionCorrect,
        wrongCount: _sessionWrong,
        missedCount: _sessionMissed,
        onStop: _stopRecitation,
      );
    }

    if (_mode == ReaderMode.listen) {
      return Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reciter.nameAr,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    'الآية ${_activeAyahIndex + 1} من ${_activeSurah.ayahs.length}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            IconButton.filled(
              style: IconButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.background,
              ),
              onPressed: () {
                if (_isPlayingAudio) {
                  _audioService.pause();
                } else {
                  _audioService.playSurahFromAyah(
                    reciter: reciter,
                    surah: _activeSurah,
                    startAyahIndex: _activeAyahIndex,
                  );
                }
              },
              icon: Icon(
                _isPlayingAudio ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 28,
              ),
            ),
          ],
        ),
      );
    }

    final displayTranscript =
        '$_committedTranscript $_liveTurnTranscript'.trim();

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _aiSourceStatus,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.mint,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  displayTranscript.isNotEmpty
                      ? displayTranscript
                      : 'اضغط على الميكروفون وابدأ التلاوة من الآية ${_activeAyahIndex + 1}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FloatingActionButton.extended(
            onPressed: _toggleListening,
            backgroundColor: _isListening ? AppColors.error : AppColors.mint,
            foregroundColor: AppColors.background,
            icon: Icon(_isListening ? Icons.stop_rounded : Icons.mic_rounded),
            label: Text(
              _isListening ? 'إيقاف' : 'تسميع',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _WordVisual {
  final String displayText;
  final Color color;
  final Color? bgColor;
  final bool isHidden;

  const _WordVisual({
    required this.displayText,
    required this.color,
    this.bgColor,
    required this.isHidden,
  });
}

class _SurahHeaderBanner extends StatelessWidget {
  final Surah surah;

  const _SurahHeaderBanner({required this.surah});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.mint.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            surah.typeArabic,
            style: TextStyle(
              color: AppColors.mint,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            surah.name,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            '${surah.ayahs.length} آية',
            style: TextStyle(
              color: AppColors.gold,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _PageDividerBanner extends StatelessWidget {
  final int pageNumber;
  final int juzNumber;

  const _PageDividerBanner({
    required this.pageNumber,
    required this.juzNumber,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(child: Divider(color: AppColors.border)),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              'الصفحة $pageNumber • الجزء $juzNumber',
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.mint,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(child: Divider(color: AppColors.border)),
        ],
      ),
    );
  }
}

class _PaperBarAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _PaperBarAction({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.mint : AppColors.textSecondary;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MushafOptionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _MushafOptionTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.heroEmerald.withValues(alpha: 0.45)
              : AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.mint : AppColors.border,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: selected ? AppColors.mint : AppColors.textSecondary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, color: AppColors.mint),
          ],
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _ModeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final chip = ChoiceChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 16,
            color: selected ? AppColors.background : AppColors.textSecondary,
          ),
          const SizedBox(width: 6),
          Text(label),
        ],
      ),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.mint,
      backgroundColor: AppColors.surface,
      labelStyle: TextStyle(
        color: selected ? AppColors.background : AppColors.textPrimary,
        fontWeight: FontWeight.w700,
        fontSize: 13,
      ),
      side: BorderSide(
        color: selected ? AppColors.mint : AppColors.border,
      ),
    );
    if (onLongPress == null) return chip;
    return GestureDetector(
      onLongPress: onLongPress,
      child: chip,
    );
  }
}

class _LiveListeningBar extends StatelessWidget {
  final String recognizedText;
  final int correctCount;
  final int wrongCount;
  final int missedCount;
  final VoidCallback onStop;

  const _LiveListeningBar({
    required this.recognizedText,
    required this.correctCount,
    required this.wrongCount,
    required this.missedCount,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.heroEmerald,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: AppColors.mint.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            children: [
              // Glowing Mint Listening Indicator
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.mint.withValues(alpha: 0.22),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.mint,
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // Title, live recognized words, and 3 counter badges
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'أستمع إليك...',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      recognizedText.isNotEmpty
                          ? recognizedText
                          : 'اقرأ الآن وسأتابع كلماتك...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _LiveCounterBadge(
                          text: '$correctCount ✓',
                          color: AppColors.mint,
                          bgColor: AppColors.mintDim,
                        ),
                        const SizedBox(width: 6),
                        _LiveCounterBadge(
                          text: '$missedCount ✗',
                          color: AppColors.error,
                          bgColor: AppColors.errorDim,
                        ),
                        const SizedBox(width: 6),
                        _LiveCounterBadge(
                          text: '$wrongCount ⊘',
                          color: AppColors.warningYellow,
                          bgColor: AppColors.warningYellowDim,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // White Circular Stop Button
              GestureDetector(
                onTap: onStop,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.ctaLight,
                  ),
                  child: Icon(
                    Icons.stop_rounded,
                    color: AppColors.background,
                    size: 24,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveCounterBadge extends StatelessWidget {
  final String text;
  final Color color;
  final Color bgColor;

  const _LiveCounterBadge({
    required this.text,
    required this.color,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

