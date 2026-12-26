import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:whisper_ggml/whisper_ggml.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/core/utils/arabic_normalizer.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/data/services/audio_player_service.dart';
import 'package:quran_ai/data/services/hybrid_ai_service.dart';
import 'package:quran_ai/state/app_state.dart';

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
  late int _activeAyahIndex;
  late int _currentPageNumber;
  late PageController _pageController;
  final GlobalKey _activeAyahKey = GlobalKey();
  final Map<int, GlobalKey> _pageKeys = {};
  Timer? _scrollSaveTimer;

  // Speech & Recording
  final SpeechToText _speech = SpeechToText();
  final AudioRecorder _recorder = AudioRecorder();
  WhisperLiveSession? _whisperSession;
  StreamSubscription? _whisperPartialsSub;
  bool _speechAvailable = false;
  bool _isListening = false;
  bool _usingLocalSpeech = false;
  bool _usingOnDeviceWhisper = false;
  bool _repeatMode = false;

  int _sessionStartAyahIndex = 0;
  String _committedTranscript = '';
  String _liveTurnTranscript = '';
  String _aiSourceStatus = 'المحرك المحلي • دون إنترنت';
  Timer? _hybridChunkTimer;
  int _chunkCounter = 0;
  bool _isProcessingChunk = false;

  // Word alignment results per ayah index (in current surah)
  final Map<int, List<WordAlignmentResult>> _alignments = {};

  // Audio player
  final AudioPlayerService _audioService = AudioPlayerService();
  bool _isPlayingAudio = false;

  String _cleanAyahText(int surahId, Ayah ayah) {
    var text = ayah.text.replaceAll('\uFEFF', '').trim();
    if (surahId != 1 && surahId != 9 && ayah.numberInSurah == 1) {
      const bismillah = 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ';
      if (text.startsWith(bismillah)) {
        text = text.substring(bismillah.length).trim();
      }
    }
    return text;
  }

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _activeAyahIndex =
        (widget.initialAyahNumber - 1).clamp(0, widget.surah.ayahs.length - 1);
    final initialAyah = widget.surah.ayahs[_activeAyahIndex];
    _currentPageNumber = initialAyah.page;
    _pageController = PageController(initialPage: (_currentPageNumber - 1).clamp(0, 603));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().updateLastRead(
            surahId: widget.surah.id,
            ayahNumber: initialAyah.numberInSurah,
            page: initialAyah.page,
          );
      _scrollToActiveAyah();
      _initSpeech();
    });

    _audioService.currentIndexStream.listen((idx) {
      if (idx != null && mounted && idx < widget.surah.ayahs.length) {
        setState(() {
          _activeAyahIndex = idx;
          _currentPageNumber = widget.surah.ayahs[idx].page;
        });
      }
    });
    _audioService.playerStateStream.listen((ps) {
      if (mounted) {
        setState(() {
          _isPlayingAudio =
              ps.playing && ps.processingState != ProcessingState.completed;
        });
      }
    });
  }

  void _scrollToActiveAyah() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (!mounted) return;
      final ctx =
          _activeAyahKey.currentContext ??
          _pageKeys[_currentPageNumber]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 350),
          alignment: 0.2,
        );
      }
    });
  }

  Future<bool> _initSpeech() async {
    try {
      final available = await _speech.initialize(
        onStatus: (status) {
          if ((status == 'done' || status == 'notListening') &&
              mounted &&
              _isListening &&
              _usingLocalSpeech) {
            // Commit current turn words and seamlessly restart listening so
            // Android doesn't stop after the first pause between ayahs.
            if (_liveTurnTranscript.trim().isNotEmpty) {
              _committedTranscript =
                  '$_committedTranscript $_liveTurnTranscript'.trim();
              _liveTurnTranscript = '';
            }
            Future.delayed(const Duration(milliseconds: 150), () {
              if (mounted && _isListening && _usingLocalSpeech) {
                _listenLocalLoop();
              }
            });
          }
        },
        onError: (err) {
          if (mounted && _isListening && _usingLocalSpeech) {
            // Recover from Android speech_timeout / no_match seamlessly
            if (err.errorMsg == 'error_speech_timeout' ||
                err.errorMsg == 'error_no_match') {
              Future.delayed(const Duration(milliseconds: 200), () {
                if (mounted && _isListening && _usingLocalSpeech) {
                  _listenLocalLoop();
                }
              });
            } else {
              setState(() {
                _aiSourceStatus = 'تنبيه التعرّف الصوتي: ${err.errorMsg}';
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
    _scrollSaveTimer?.cancel();
    _hybridChunkTimer?.cancel();
    _whisperPartialsSub?.cancel();
    _whisperSession?.stop();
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
    final useOnDeviceWhisper = state.whisperModelReady;
    final useCloudRecorder = !useOnDeviceWhisper &&
        state.aiEngineMode == AiEngineMode.hybridTarteel &&
        state.huggingFaceToken.trim().isNotEmpty;

    setState(() {
      _isListening = true;
      _sessionStartAyahIndex = _activeAyahIndex;
      _committedTranscript = '';
      _liveTurnTranscript = '';
      _usingOnDeviceWhisper = useOnDeviceWhisper;
      _usingLocalSpeech = !useOnDeviceWhisper && !useCloudRecorder;
      _aiSourceStatus = useOnDeviceWhisper
          ? 'whisper-base-ar-quran • يعمل على الجهاز دون إنترنت'
          : (useCloudRecorder
              ? 'جاري التسميع المستمر عبر السحابة...'
              : 'جاري التسميع المستمر بالمحرك المحلي...');
    });

    if (useOnDeviceWhisper) {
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
        final prompt = _cleanAyahText(
          widget.surah.id,
          widget.surah.ayahs[_activeAyahIndex],
        );
        final session = await state.whisperService.startLiveSession(
          pcm16Stream: pcmStream,
          initialPrompt: prompt,
        );
        _whisperSession = session;
        _whisperPartialsSub?.cancel();
        _whisperPartialsSub = session.partials.listen((partial) {
          if (!mounted || !_isListening) return;
          final txt = partial.trim();
          if (txt.isEmpty) return;
          setState(() {
            _committedTranscript = txt;
          });
          _evaluateContinuousSession(txt, persistResult: false);
        });
      } catch (e) {
        if (mounted) {
          setState(() {
            _isListening = false;
            _aiSourceStatus = 'تعذّر تشغيل whisper-base-ar-quran: $e';
          });
        }
      }
      return;
    }

    if (useCloudRecorder) {
      try {
        final hasPerm = await _recorder.hasPermission();
        if (!hasPerm) {
          if (mounted) {
            setState(() {
              _isListening = false;
              _aiSourceStatus = 'يرجى منح صلاحية الميكروفون للتسجيل';
            });
          }
          return;
        }
        await _startNextHybridChunk();
        _hybridChunkTimer?.cancel();
        _hybridChunkTimer = Timer.periodic(
          const Duration(seconds: 5),
          (_) => _rotateAndTranscribeHybridChunk(),
        );
      } catch (_) {
        if (mounted) {
          setState(() {
            _isListening = false;
            _aiSourceStatus = 'تعذّر تشغيل الميكروفون للتسجيل';
          });
        }
      }
      return;
    }

    if (!_speechAvailable) {
      await _initSpeech();
    }

    if (!_speechAvailable) {
      if (mounted) {
        setState(() {
          _isListening = false;
          _aiSourceStatus =
              'حمّل نموذج whisper-base-ar-quran (81 MB) من الإعدادات لتسميع أدق دون إنترنت';
        });
      }
      return;
    }

    await _listenLocalLoop();
  }

  Future<void> _listenLocalLoop() async {
    if (!mounted || !_isListening || !_usingLocalSpeech) return;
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
          setState(() {
            _liveTurnTranscript = res.recognizedWords;
          });
          final combined =
              '$_committedTranscript $_liveTurnTranscript'.trim();
          _evaluateContinuousSession(combined, persistResult: false);
        },
      );
    } catch (_) {}
  }

  Future<void> _startNextHybridChunk() async {
    final dir = await getTemporaryDirectory();
    _chunkCounter++;
    final path = '${dir.path}/recitation_chunk_$_chunkCounter.wav';
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: path,
    );
  }

  Future<void> _rotateAndTranscribeHybridChunk() async {
    if (!mounted || !_isListening || _isProcessingChunk) return;
    _isProcessingChunk = true;
    try {
      final finishedPath = await _recorder.stop();
      if (_isListening) {
        await _startNextHybridChunk();
      }
      if (finishedPath != null && File(finishedPath).existsSync()) {
        final bytes = await File(finishedPath).readAsBytes();
        await _transcribeHybridBytes(bytes, persistResult: false);
      }
    } catch (_) {
    } finally {
      _isProcessingChunk = false;
    }
  }

  Future<void> _transcribeHybridBytes(
    Uint8List audioBytes, {
    required bool persistResult,
  }) async {
    if (!mounted || audioBytes.isEmpty) return;
    final state = context.read<AppState>();
    final result = await state.aiService.transcribeWithTarteelOrFallback(
      audioBytes: audioBytes,
      localTranscriptFallback: '',
      huggingFaceToken: state.huggingFaceToken,
      mode: state.aiEngineMode,
    );
    if (!mounted) return;
    setState(() {
      _aiSourceStatus = result.sourceLabel;
      if (result.text.isNotEmpty) {
        _committedTranscript =
            '$_committedTranscript ${result.text}'.trim();
      }
    });
    if (_committedTranscript.isNotEmpty) {
      await _evaluateContinuousSession(
        _committedTranscript,
        persistResult: persistResult,
      );
    }
  }

  Future<void> _stopRecitation() async {
    if (!_isListening) return;
    _hybridChunkTimer?.cancel();
    setState(() {
      _isListening = false;
      if (_usingOnDeviceWhisper) {
        _aiSourceStatus = 'جاري إنهاء التحقق عبر whisper-base-ar-quran...';
      } else if (!_usingLocalSpeech) {
        _aiSourceStatus = 'جاري تحليل المقطع الأخير...';
      }
    });

    if (_usingOnDeviceWhisper) {
      try {
        await _recorder.stop();
        await _whisperPartialsSub?.cancel();
        final finalResult = await _whisperSession?.stop();
        _whisperSession = null;
        final finalText = (finalResult ?? _committedTranscript).trim();
        if (!mounted) return;
        setState(() {
          _committedTranscript = finalText;
          _aiSourceStatus = finalText.isNotEmpty
              ? 'whisper-base-ar-quran • تم التحقق'
              : 'لم يتم التقاط صوت واضح، حاول مجدداً';
        });
        if (finalText.isNotEmpty) {
          await _evaluateContinuousSession(finalText, persistResult: true);
        }
      } catch (e) {
        if (mounted) {
          setState(() => _aiSourceStatus = 'خطأ في التحقق: $e');
        }
      }
      return;
    }

    if (_usingLocalSpeech) {
      try {
        await _speech.stop();
      } catch (_) {}

      final finalText =
          '$_committedTranscript $_liveTurnTranscript'.trim();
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
      return;
    }

    try {
      final path = await _recorder.stop();
      if (path != null && File(path).existsSync()) {
        final bytes = await File(path).readAsBytes();
        await _transcribeHybridBytes(bytes, persistResult: true);
      } else if (_committedTranscript.isNotEmpty) {
        await _evaluateContinuousSession(
          _committedTranscript,
          persistResult: true,
        );
      }
    } catch (_) {}
  }

  Future<void> _evaluateContinuousSession(
    String spokenText, {
    required bool persistResult,
  }) async {
    final state = context.read<AppState>();
    final ayahTexts = widget.surah.ayahs
        .map((a) => _cleanAyahText(widget.surah.id, a))
        .toList();
    final multi = RecitationAligner.alignAcrossAyahs(
      ayahTexts: ayahTexts,
      startAyahIndex: _sessionStartAyahIndex,
      spokenText: spokenText,
    );

    final previousActive = _activeAyahIndex;
    setState(() {
      _alignments.addAll(multi.alignments);
      _activeAyahIndex = multi.activeAyahIndex;
      _currentPageNumber = widget.surah.ayahs[_activeAyahIndex].page;
    });

    if (_activeAyahIndex != previousActive) {
      if (state.mushafDisplayMode == MushafDisplayMode.paperPaged &&
          _pageController.hasClients) {
        final targetPageIdx = (_currentPageNumber - 1).clamp(0, 603);
        if (_pageController.page?.round() != targetPageIdx) {
          _pageController.animateToPage(
            targetPageIdx,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      } else {
        _scrollToActiveAyah();
      }
    }

    if (persistResult) {
      var correct = 0;
      var total = 0;
      final newMistakes = <MistakeRecord>[];

      multi.alignments.forEach((ayahIdx, aligned) {
        final ayah = widget.surah.ayahs[ayahIdx];
        for (final w in aligned) {
          if (w.status == WordMatchStatus.pending) continue;
          total++;
          if (w.status == WordMatchStatus.correct) {
            correct++;
          } else if (w.status == WordMatchStatus.wrong ||
              w.status == WordMatchStatus.missed) {
            newMistakes.add(
              MistakeRecord(
                id: '${widget.surah.id}:${ayah.numberInSurah}:${w.index}:${DateTime.now().millisecondsSinceEpoch}',
                surahId: widget.surah.id,
                surahName: widget.surah.name,
                ayahNumber: ayah.numberInSurah,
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
      });

      if (total > 0) {
        final activeAyah = widget.surah.ayahs[_activeAyahIndex];
        await state.recordRecitationSession(
          correctWords: correct,
          totalWords: total,
          newMistakes: newMistakes,
          ayahsCompleted: multi.alignments.length,
        );
        await state.updateLastRead(
          surahId: widget.surah.id,
          ayahNumber: activeAyah.numberInSurah,
          page: activeAyah.page,
        );
      }
    }
  }

  void _showSimulationDialog() {
    final nextIdx = (_activeAyahIndex + 1).clamp(0, widget.surah.ayahs.length - 1);
    final sample = nextIdx > _activeAyahIndex
        ? '${widget.surah.ayahs[_activeAyahIndex].text} ${widget.surah.ayahs[nextIdx].text}'
        : widget.surah.ayahs[_activeAyahIndex].text;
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
            const Text(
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
                _aiSourceStatus = 'محاكاة مطابقة قرآنية ذكية';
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
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final currentMode = context.watch<AppState>().mushafDisplayMode;
            final currentFontSize = context.watch<AppState>().quranFontSize;

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'نمط عرض المصحف والخط',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  _MushafOptionTile(
                    title: 'بطاقات الآيات',
                    subtitle: 'عرض كل آية في بطاقة مستقلة مع أزرار العلامة والتشغيل',
                    icon: Icons.view_agenda_outlined,
                    selected: currentMode == MushafDisplayMode.cards,
                    onTap: () {
                      state.setMushafDisplayMode(MushafDisplayMode.cards);
                      Navigator.pop(ctx);
                      _scrollToActiveAyah();
                    },
                  ),
                  const SizedBox(height: 8),
                  _MushafOptionTile(
                    title: 'مصحف ورقي متصل',
                    subtitle: 'نص متصل مع فواصل واضحة بين الصفحات ومتابعة من حيث توقفت',
                    icon: Icons.menu_book_rounded,
                    selected: currentMode == MushafDisplayMode.paperContinuous,
                    onTap: () {
                      state.setMushafDisplayMode(
                          MushafDisplayMode.paperContinuous);
                      Navigator.pop(ctx);
                      _scrollToActiveAyah();
                    },
                  ),
                  const SizedBox(height: 8),
                  _MushafOptionTile(
                    title: 'مصحف ورقي (كل صفحة على حدة)',
                    subtitle: 'تصفّح صفحات المصحف الورقي صفحةً بصفحة (1–604)',
                    icon: Icons.auto_stories_rounded,
                    selected: currentMode == MushafDisplayMode.paperPaged,
                    onTap: () {
                      state.setMushafDisplayMode(MushafDisplayMode.paperPaged);
                      Navigator.pop(ctx);
                      final targetPage =
                          (widget.surah.ayahs[_activeAyahIndex].page - 1)
                              .clamp(0, 603);
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (_pageController.hasClients) {
                          _pageController.jumpToPage(targetPage);
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'حجم الخط',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${currentFontSize.round()}',
                        style: const TextStyle(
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
                    onChanged: (v) {
                      state.updateSettings(fontSize: v);
                      setModalState(() {});
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final reciter = state.currentReciter;
    final activeAyah = widget.surah.ayahs[_activeAyahIndex];
    final isPaper = state.mushafDisplayMode != MushafDisplayMode.cards;
    final isActiveBookmarked =
        state.isBookmarked(widget.surah.id, activeAyah.numberInSurah);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.surah.name),
            Text(
              'الجزء ${activeAyah.juz} • الصفحة $_currentPageNumber',
              style: const TextStyle(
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
            tooltip: 'تبديل نمط المصحف',
          ),
          IconButton(
            onPressed: () => state.toggleBookmark(
              surah: widget.surah,
              ayah: activeAyah,
            ),
            icon: Icon(
              isActiveBookmarked
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              color: isActiveBookmarked ? AppColors.gold : null,
            ),
            tooltip: 'حفظ علامة',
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
          _buildContinuousPaperBody(context, state),
        MushafDisplayMode.paperPaged => _buildPagedPaperBody(context, state),
      },
      bottomNavigationBar: isPaper
          ? _buildFloatingPaperBottomBar(context, state, reciter)
          : _buildBottomActionBar(context, state, reciter),
    );
  }

  /// Continuous Paper Mushaf grouped by Page with Page Dividers,
  /// Auto-Scroll to active Ayah, and automatic scroll-based lastRead saving.
  Widget _buildContinuousPaperBody(BuildContext context, AppState state) {
    final hideUnrevealed = _mode == ReaderMode.hideMemorize;

    final pages = <int, List<int>>{};
    for (var i = 0; i < widget.surah.ayahs.length; i++) {
      final p = widget.surah.ayahs[i].page;
      pages.putIfAbsent(p, () => []).add(i);
    }
    final pageNumbers = pages.keys.toList()..sort();
    for (final p in pageNumbers) {
      _pageKeys.putIfAbsent(p, () => GlobalKey());
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollEndNotification ||
            notification is ScrollUpdateNotification) {
          _scrollSaveTimer?.cancel();
          _scrollSaveTimer = Timer(const Duration(milliseconds: 250), () {
            if (!mounted) return;
            int? visiblePage;
            for (final p in pageNumbers) {
              final ctx = _pageKeys[p]?.currentContext;
              if (ctx == null) continue;
              final box = ctx.findRenderObject() as RenderBox?;
              if (box == null || !box.hasSize) continue;
              final dy = box.localToGlobal(Offset.zero).dy;
              if (dy <= 220) {
                visiblePage = p;
              }
            }
            visiblePage ??= pageNumbers.isNotEmpty ? pageNumbers.first : null;
            if (visiblePage != null && visiblePage != _currentPageNumber) {
              final firstAyahIdx = pages[visiblePage]!.first;
              final firstAyah = widget.surah.ayahs[firstAyahIdx];
              setState(() {
                _currentPageNumber = visiblePage!;
                _activeAyahIndex = firstAyahIdx;
              });
              state.updateLastRead(
                surahId: widget.surah.id,
                ayahNumber: firstAyah.numberInSurah,
                page: visiblePage,
              );
            }
          });
        }
        return false;
      },
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SurahHeaderBanner(surah: widget.surah),
            if (widget.surah.id != 1 && widget.surah.id != 9) ...[
              const SizedBox(height: 16),
              Center(
                child: Text(
                  'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
                  textAlign: TextAlign.center,
                  style: AppTheme.quranTextStyle(
                      fontSize: state.quranFontSize + 1),
                ),
              ),
            ],
            const SizedBox(height: 12),
            for (var pIdx = 0; pIdx < pageNumbers.length; pIdx++) ...[
              Container(
                key: _pageKeys[pageNumbers[pIdx]],
                child: _PageDividerBanner(
                  pageNumber: pageNumbers[pIdx],
                  juzNumber:
                      widget.surah.ayahs[pages[pageNumbers[pIdx]]!.first].juz,
                ),
              ),
              RichText(
                textAlign: TextAlign.justify,
                textDirection: TextDirection.rtl,
                text: TextSpan(
                  children: [
                    for (final ayahIdx in pages[pageNumbers[pIdx]]!)
                      ..._buildPaperAyahSpans(
                        state: state,
                        surah: widget.surah,
                        indexInSurah: ayahIdx,
                        ayah: widget.surah.ayahs[ayahIdx],
                        hideUnrevealed: hideUnrevealed,
                        attachActiveKey: ayahIdx == _activeAyahIndex,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
          ],
        ),
      ),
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
        setState(() => _currentPageNumber = newPage);
        final pageAyahs = state.repository.getAyahsForPage(newPage);
        if (pageAyahs.isNotEmpty) {
          final first = pageAyahs.first;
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
          return const Center(
            child: Text(
              'لا توجد آيات في هذه الصفحة',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          );
        }

        // Group consecutive ayahs on this page by surah
        final segments = <List<dynamic>>[];
        for (final item in items) {
          if (segments.isEmpty || segments.last.first.surah.id != item.surah.id) {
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
                          attachActiveKey: false,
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
    required bool attachActiveKey,
  }) {
    final isSameSurah = surah.id == widget.surah.id;
    final isActive = isSameSurah && indexInSurah == _activeAyahIndex;
    final alignment = isSameSurah ? _alignments[indexInSurah] : null;
    final words = ArabicNormalizer.splitWords(_cleanAyahText(surah.id, ayah));

    final tapRecognizer = TapGestureRecognizer()
      ..onTap = () {
        if (isSameSurah) {
          setState(() {
            _activeAyahIndex = indexInSurah;
            _currentPageNumber = ayah.page;
          });
        }
        state.updateLastRead(
          surahId: surah.id,
          ayahNumber: ayah.numberInSurah,
          page: ayah.page,
        );
      };

    final spans = <InlineSpan>[];
    if (attachActiveKey) {
      spans.add(
        WidgetSpan(
          child: SizedBox(key: _activeAyahKey, width: 1, height: 1),
        ),
      );
    }

    for (var wIdx = 0; wIdx < words.length; wIdx++) {
      final wordResult =
          alignment != null && wIdx < alignment.length ? alignment[wIdx] : null;

      final styleResult = _resolveWordVisuals(
        word: words[wIdx],
        wordResult: wordResult,
        isActiveAyah: isActive,
        hideUnrevealed: hideUnrevealed,
      );

      spans.add(
        TextSpan(
          text: '${styleResult.displayText} ',
          recognizer: tapRecognizer,
          style: AppTheme.quranTextStyle(
            fontSize: state.quranFontSize,
            color: styleResult.color,
          ).copyWith(backgroundColor: styleResult.bgColor),
        ),
      );
    }

    spans.add(
      TextSpan(
        text: ' ﴿${_toArabicIndicDigits(ayah.numberInSurah)}﴾  ',
        recognizer: tapRecognizer,
        style: AppTheme.quranTextStyle(
          fontSize: state.quranFontSize - 2,
          color: isActive ? AppColors.gold : AppColors.mint,
        ),
      ),
    );
    return spans;
  }

  /// Centralized word coloring rules:
  /// - correct -> Mint Green
  /// - wrong (غير مقروءة جيداً) -> Yellow (AppColors.warningYellow)
  /// - missed (منسية في الإخفاء أو القراءة) -> Red (AppColors.error) and revealed
  _WordVisual _resolveWordVisuals({
    required String word,
    required WordAlignmentResult? wordResult,
    required bool isActiveAyah,
    required bool hideUnrevealed,
  }) {
    Color color = AppColors.textPrimary;
    Color? bgColor =
        isActiveAyah ? AppColors.heroEmerald.withValues(alpha: 0.35) : null;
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
    final isHiddenMode = _mode == ReaderMode.hideMemorize;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isListening || _liveTurnTranscript.isNotEmpty || _committedTranscript.isNotEmpty)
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
                        style: const TextStyle(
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
                    onTap: () {
                      if (_isPlayingAudio) {
                        _audioService.pause();
                      } else {
                        setState(() => _mode = ReaderMode.listen);
                        _audioService.playSurahFromAyah(
                          reciter: reciter,
                          surah: widget.surah,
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
                label: 'تسميع AI',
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
                onTap: () => setState(() => _mode = ReaderMode.listen),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Column(
              children: List.generate(widget.surah.ayahs.length, (index) {
                final ayah = widget.surah.ayahs[index];
                final isActive = index == _activeAyahIndex;
                final isBookmarked =
                    state.isBookmarked(widget.surah.id, ayah.numberInSurah);
                final alignment = _alignments[index];

                return GestureDetector(
                  key: isActive ? _activeAyahKey : null,
                  onTap: () {
                    setState(() {
                      _activeAyahIndex = index;
                      _currentPageNumber = ayah.page;
                    });
                    state.updateLastRead(
                      surahId: widget.surah.id,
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
                            Container(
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
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.mint,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Row(
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => state.toggleBookmark(
                                    surah: widget.surah,
                                    ayah: ayah,
                                  ),
                                  icon: Icon(
                                    isBookmarked
                                        ? Icons.bookmark_rounded
                                        : Icons.bookmark_border_rounded,
                                    color: isBookmarked
                                        ? AppColors.gold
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
                                      surah: widget.surah,
                                      startAyahIndex: index,
                                    );
                                  },
                                  icon: const Icon(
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
                          ayah: ayah,
                          fontSize: state.quranFontSize,
                          alignment: alignment,
                          hideUnrevealed: _mode == ReaderMode.hideMemorize,
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAyahText({
    required Ayah ayah,
    required double fontSize,
    required List<WordAlignmentResult>? alignment,
    required bool hideUnrevealed,
  }) {
    final words = ArabicNormalizer.splitWords(ayah.text);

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
          child: Text(
            vis.displayText,
            style: AppTheme.quranTextStyle(fontSize: fontSize, color: vis.color),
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
    if (_mode == ReaderMode.listen) {
      return Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
        decoration: const BoxDecoration(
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
                    'الآية ${_activeAyahIndex + 1} من ${widget.surah.ayahs.length}',
                    style: const TextStyle(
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
                    surah: widget.surah,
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
      decoration: const BoxDecoration(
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
                  style: const TextStyle(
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
                  style: const TextStyle(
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
            style: const TextStyle(
              color: AppColors.mint,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            surah.name,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            '${surah.ayahs.length} آية',
            style: const TextStyle(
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
          const Expanded(child: Divider(color: AppColors.border)),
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
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.mint,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const Expanded(child: Divider(color: AppColors.border)),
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

  const _PaperBarAction({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.mint : AppColors.textSecondary;
    return InkWell(
      onTap: onTap,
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
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(Icons.check_circle_rounded, color: AppColors.mint),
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

  const _ModeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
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
  }
}
