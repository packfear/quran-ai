import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/core/utils/arabic_normalizer.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/data/services/audio_player_service.dart';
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

  // Speech & Recording
  final SpeechToText _speech = SpeechToText();
  final AudioRecorder _recorder = AudioRecorder();
  bool _speechAvailable = false;
  bool _isListening = false;
  String _liveTranscript = '';
  String _aiSourceStatus = 'المحرك المحلي • دون إنترنت';
  String? _recordingPath;

  // Word alignment results per ayah index
  final Map<int, List<WordAlignmentResult>> _alignments = {};

  // Audio player
  final AudioPlayerService _audioService = AudioPlayerService();
  bool _isPlayingAudio = false;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _activeAyahIndex =
        (widget.initialAyahNumber - 1).clamp(0, widget.surah.ayahs.length - 1);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ayah = widget.surah.ayahs[_activeAyahIndex];
      context.read<AppState>().updateLastRead(
            surahId: widget.surah.id,
            ayahNumber: ayah.numberInSurah,
            page: ayah.page,
          );
      _initSpeech();
    });

    _audioService.currentIndexStream.listen((idx) {
      if (idx != null && mounted && idx < widget.surah.ayahs.length) {
        setState(() => _activeAyahIndex = idx);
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

  Future<bool> _initSpeech() async {
    try {
      final available = await _speech.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            if (mounted && _isListening && _usingLocalSpeech) {
              _stopRecitation();
            }
          }
        },
        onError: (err) {
          if (mounted) {
            setState(() {
              _aiSourceStatus = 'تنبيه التعرّف الصوتي: ${err.errorMsg}';
              _isListening = false;
            });
          }
        },
      );
      if (mounted) setState(() => _speechAvailable = available);
      return available;
    } catch (_) {
      return false;
    }
  }

  bool _usingLocalSpeech = false;

  @override
  void dispose() {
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
    final useCloudRecorder = state.aiEngineMode.name == 'hybridTarteel' &&
        state.huggingFaceToken.trim().isNotEmpty;

    setState(() {
      _isListening = true;
      _liveTranscript = '';
      _usingLocalSpeech = !useCloudRecorder;
      _aiSourceStatus = useCloudRecorder
          ? 'جاري التسجيل لـ Tarteel AI... اضغط إيقاف عند الانتهاء'
          : 'جاري الاستماع بالمحرك المحلي...';
    });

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
        final dir = await getTemporaryDirectory();
        _recordingPath = '${dir.path}/recitation_clip.wav';
        await _recorder.start(
          const RecordConfig(
            encoder: AudioEncoder.wav,
            sampleRate: 16000,
            numChannels: 1,
          ),
          path: _recordingPath!,
        );
      } catch (e) {
        if (mounted) {
          setState(() {
            _isListening = false;
            _aiSourceStatus = 'تعذّر تشغيل الميكروفون للتسجيل';
          });
        }
      }
      return;
    }

    // Local Offline Mode: exclusively use speech_to_text (no concurrent AudioRecorder!)
    if (!_speechAvailable) {
      await _initSpeech();
    }

    if (!_speechAvailable) {
      if (mounted) {
        setState(() {
          _isListening = false;
          _aiSourceStatus =
              'التعرّف الصوتي غير متاح على الجهاز — تأكد من صلاحية الميكروفون أو جرّب رمز Hugging Face / المحاكاة';
        });
      }
      return;
    }

    await _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: 'ar-SA',
        partialResults: true,
      ),
      onResult: (res) {
        if (!mounted) return;
        setState(() {
          _liveTranscript = res.recognizedWords;
          _evaluateActiveAyah(res.recognizedWords, persistResult: false);
        });
      },
    );
  }

  Future<void> _stopRecitation() async {
    if (!_isListening) return;
    setState(() {
      _isListening = false;
      if (!_usingLocalSpeech) {
        _aiSourceStatus = 'جاري تحليل التلاوة عبر Tarteel AI...';
      }
    });

    if (_usingLocalSpeech) {
      try {
        await _speech.stop();
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _aiSourceStatus = _liveTranscript.isNotEmpty
            ? 'المحرك المحلي • تم التحقق'
            : 'لم يتم التقاط صوت واضح، حاول مجدداً';
      });
      if (_liveTranscript.isNotEmpty) {
        await _evaluateActiveAyah(_liveTranscript, persistResult: true);
      }
      return;
    }

    Uint8List? audioBytes;
    try {
      final path = await _recorder.stop();
      if (path != null && File(path).existsSync()) {
        audioBytes = await File(path).readAsBytes();
      }
    } catch (_) {}

    if (!mounted) return;
    final state = context.read<AppState>();
    final result = await state.aiService.transcribeWithTarteelOrFallback(
      audioBytes: audioBytes,
      localTranscriptFallback: _liveTranscript,
      huggingFaceToken: state.huggingFaceToken,
      mode: state.aiEngineMode,
    );

    if (!mounted) return;
    setState(() {
      _aiSourceStatus = result.sourceLabel;
      if (result.text.isNotEmpty) {
        _liveTranscript = result.text;
      }
    });

    if (_liveTranscript.isNotEmpty) {
      await _evaluateActiveAyah(_liveTranscript, persistResult: true);
    }
  }

  Future<void> _evaluateActiveAyah(
    String spokenText, {
    required bool persistResult,
  }) async {
    final state = context.read<AppState>();
    final ayah = widget.surah.ayahs[_activeAyahIndex];
    final aligned = state.aiService.evaluateRecitation(
      expectedUthmaniText: ayah.text,
      spokenText: spokenText,
    );

    setState(() {
      _alignments[_activeAyahIndex] = aligned;
    });

    if (persistResult) {
      var correct = 0;
      final newMistakes = <MistakeRecord>[];
      for (final w in aligned) {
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

      await state.recordRecitationSession(
        correctWords: correct,
        totalWords: aligned.length,
        newMistakes: newMistakes,
      );
      await state.updateLastRead(
        surahId: widget.surah.id,
        ayahNumber: ayah.numberInSurah,
        page: ayah.page,
      );
    }
  }

  void _showSimulationDialog() {
    final ayah = widget.surah.ayahs[_activeAyahIndex];
    final controller = TextEditingController(
      text: ArabicNormalizer.normalize(ayah.text),
    );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('تجربة التسميع والمطابقة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'عدّل النص أو احذف كلمة لمحاكاة التسميع واختبار كشف الأخطاء:',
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
                _liveTranscript = text;
                _aiSourceStatus = 'محاكاة مطابقة قرآنية ذكية';
              });
              _evaluateActiveAyah(text, persistResult: true);
            },
            child: const Text('تحقق من التلاوة'),
          ),
        ],
      ),
    );
  }

  bool _repeatMode = false;

  String _ayahDisplayText(AppState state, Ayah ayah) {
    if (state.mushafDisplayMode == MushafDisplayMode.paperIndoPak) {
      return state.repository.getIndoPakText(widget.surah.id, ayah.numberInSurah) ??
          ayah.text;
    }
    return ayah.text;
  }

  TextStyle _scriptStyle(AppState state, {required double fontSize, Color? color}) {
    if (state.mushafDisplayMode == MushafDisplayMode.paperIndoPak) {
      return AppTheme.indoPakTextStyle(fontSize: fontSize, color: color);
    }
    return AppTheme.quranTextStyle(fontSize: fontSize, color: color);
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
                    subtitle: 'العرض الافتراضي مع أزرار العلامة والتشغيل لكل آية',
                    icon: Icons.view_agenda_outlined,
                    selected: currentMode == MushafDisplayMode.cards,
                    onTap: () {
                      state.setMushafDisplayMode(MushafDisplayMode.cards);
                      Navigator.pop(ctx);
                    },
                  ),
                  const SizedBox(height: 8),
                  _MushafOptionTile(
                    title: 'مصحف ورقي (رسم عثماني)',
                    subtitle: 'صفحة مصحف المدينة المتصلة مع فواصل الآيات المزخرفة',
                    icon: Icons.menu_book_rounded,
                    selected: currentMode == MushafDisplayMode.paperMadani,
                    onTap: () {
                      state.setMushafDisplayMode(MushafDisplayMode.paperMadani);
                      Navigator.pop(ctx);
                    },
                  ),
                  const SizedBox(height: 8),
                  _MushafOptionTile(
                    title: 'مصحف Indo-Pak Script',
                    subtitle: 'النص القرآني بالرسم الباكستاني/الهندي المتصل',
                    icon: Icons.auto_stories_rounded,
                    selected: currentMode == MushafDisplayMode.paperIndoPak,
                    onTap: () async {
                      await state.setMushafDisplayMode(
                          MushafDisplayMode.paperIndoPak);
                      if (ctx.mounted) Navigator.pop(ctx);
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
              'الجزء ${activeAyah.juz} • الصفحة ${activeAyah.page}',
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
            icon: const Icon(Icons.translate_rounded),
            tooltip: 'تبديل نمط المصحف والخط',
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
      body: isPaper
          ? _buildPaperMushafBody(context, state)
          : _buildCardsMushafBody(context, state, reciter),
      bottomNavigationBar: isPaper
          ? _buildFloatingPaperBottomBar(context, state, reciter)
          : _buildBottomActionBar(context, state, reciter),
    );
  }

  Widget _buildPaperMushafBody(BuildContext context, AppState state) {
    final hideUnrevealed = _mode == ReaderMode.hideMemorize;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
      children: [
        // Ornamental Surah Banner matching reference screenshot
        Container(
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
                widget.surah.typeArabic,
                style: const TextStyle(
                  color: AppColors.mint,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                widget.surah.name,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                '${widget.surah.ayahs.length} آية',
                style: const TextStyle(
                  color: AppColors.gold,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (widget.surah.id != 1 && widget.surah.id != 9) ...[
          Center(
            child: Text(
              state.mushafDisplayMode == MushafDisplayMode.paperIndoPak
                  ? 'بِسۡمِ اللهِ الرَّحۡمٰنِ الرَّحِيۡمِ'
                  : 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
              textAlign: TextAlign.center,
              style: _scriptStyle(state, fontSize: state.quranFontSize + 1),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Flowing continuous Paper Mushaf text
        RichText(
          textAlign: TextAlign.justify,
          textDirection: TextDirection.rtl,
          text: TextSpan(
            children: [
              for (var i = 0; i < widget.surah.ayahs.length; i++) ...[
                ..._buildPaperAyahSpans(
                  state: state,
                  index: i,
                  ayah: widget.surah.ayahs[i],
                  hideUnrevealed: hideUnrevealed,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  List<InlineSpan> _buildPaperAyahSpans({
    required AppState state,
    required int index,
    required Ayah ayah,
    required bool hideUnrevealed,
  }) {
    final isActive = index == _activeAyahIndex;
    final alignment = _alignments[index];
    final text = _ayahDisplayText(state, ayah);
    final words = ArabicNormalizer.splitWords(text);

    final tapRecognizer = TapGestureRecognizer()
      ..onTap = () {
        setState(() => _activeAyahIndex = index);
        state.updateLastRead(
          surahId: widget.surah.id,
          ayahNumber: ayah.numberInSurah,
          page: ayah.page,
        );
      };

    final spans = <InlineSpan>[];
    for (var wIdx = 0; wIdx < words.length; wIdx++) {
      final wordResult =
          alignment != null && wIdx < alignment.length ? alignment[wIdx] : null;

      Color color = isActive ? AppColors.textPrimary : AppColors.textPrimary;
      Color? bgColor =
          isActive ? AppColors.heroEmerald.withValues(alpha: 0.38) : null;
      var displayWord = words[wIdx];

      if (wordResult != null) {
        switch (wordResult.status) {
          case WordMatchStatus.correct:
            color = AppColors.mint;
            break;
          case WordMatchStatus.wrong:
            color = AppColors.error;
            bgColor = AppColors.errorDim;
            break;
          case WordMatchStatus.missed:
            color = AppColors.gold;
            bgColor = AppColors.goldDim;
            break;
          case WordMatchStatus.pending:
            if (hideUnrevealed) {
              displayWord = '••••';
              color = AppColors.textMuted;
            }
            break;
        }
      } else if (hideUnrevealed) {
        displayWord = '••••';
        color = AppColors.textMuted;
      }

      spans.add(
        TextSpan(
          text: '$displayWord ',
          recognizer: tapRecognizer,
          style: _scriptStyle(
            state,
            fontSize: state.quranFontSize,
            color: color,
          ).copyWith(backgroundColor: bgColor),
        ),
      );
    }

    // Ornamental Ayah end marker ﴿١﴾
    spans.add(
      TextSpan(
        text: ' ﴿${_toArabicIndicDigits(ayah.numberInSurah)}﴾  ',
        recognizer: tapRecognizer,
        style: _scriptStyle(
          state,
          fontSize: state.quranFontSize - 2,
          color: isActive ? AppColors.gold : AppColors.mint,
        ),
      ),
    );
    return spans;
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
            if (_isListening || _liveTranscript.isNotEmpty)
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
                        _liveTranscript.isNotEmpty
                            ? '$_aiSourceStatus: $_liveTranscript'
                            : _aiSourceStatus,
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
        // Mode Switcher Bar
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

        // Ayah List
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: widget.surah.ayahs.length,
            itemBuilder: (context, index) {
              final ayah = widget.surah.ayahs[index];
              final isActive = index == _activeAyahIndex;
              final isBookmarked =
                  state.isBookmarked(widget.surah.id, ayah.numberInSurah);
              final alignment = _alignments[index];

              return GestureDetector(
                onTap: () {
                  setState(() => _activeAyahIndex = index);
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
                        state: state,
                        ayah: ayah,
                        fontSize: state.quranFontSize,
                        alignment: alignment,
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
    required AppState state,
    required Ayah ayah,
    required double fontSize,
    required List<WordAlignmentResult>? alignment,
    required bool hideUnrevealed,
  }) {
    final words = ArabicNormalizer.splitWords(_ayahDisplayText(state, ayah));

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: List.generate(words.length, (i) {
        final wordResult =
            alignment != null && i < alignment.length ? alignment[i] : null;

        Color color = AppColors.textPrimary;
        Color? bgColor;
        var isHidden = false;

        if (wordResult != null) {
          switch (wordResult.status) {
            case WordMatchStatus.correct:
              color = AppColors.mint;
              break;
            case WordMatchStatus.wrong:
              color = AppColors.error;
              bgColor = AppColors.errorDim;
              break;
            case WordMatchStatus.missed:
              color = AppColors.gold;
              bgColor = AppColors.goldDim;
              break;
            case WordMatchStatus.pending:
              if (hideUnrevealed) isHidden = true;
              break;
          }
        } else if (hideUnrevealed) {
          isHidden = true;
        }

        if (isHidden) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '••••',
              style: _scriptStyle(
                state,
                fontSize: fontSize,
                color: AppColors.textMuted,
              ),
            ),
          );
        }

        return Container(
          padding: bgColor != null
              ? const EdgeInsets.symmetric(horizontal: 4, vertical: 1)
              : EdgeInsets.zero,
          decoration: bgColor != null
              ? BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(6),
                )
              : null,
          child: Text(
            words[i],
            style: _scriptStyle(state, fontSize: fontSize, color: color),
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
                  _liveTranscript.isNotEmpty
                      ? _liveTranscript
                      : 'اضغط على الميكروفون وابدأ التلاوة للآية ${_activeAyahIndex + 1}',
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
