import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:whisper_ggml/whisper_ggml.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/data/repositories/quran_repository.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/screens/reader_screen.dart';
import 'package:quran_ai/ui/widgets/bookmark_note_sheet.dart';

class MushafScreen extends StatefulWidget {
  const MushafScreen({super.key});

  @override
  State<MushafScreen> createState() => _MushafScreenState();
}

class _MushafScreenState extends State<MushafScreen> {
  final TextEditingController _searchController = TextEditingController();
  int _selectedSegment = 0; // 0 = السور, 1 = الأجزاء, 2 = العلامات
  String _query = '';
  BookmarkCategory? _selectedBookmarkCategory;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openVoiceSearch(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _VoiceSearchSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final repo = state.repository;
    final lastSurah = state.lastSurah;

    final filteredSurahs = repo.searchSurahs(_query);
    final ayahHits = _query.trim().length >= 2
        ? repo.searchAyahs(_query, limit: 12)
        : const [];

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'المصحف',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'مصحف المدينة • برواية ${state.riwayah.label}',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),

                // Search Bar with Shazam-for-Quran Voice Search Mic Icon
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'ابحث عن سورة أو آية أو كلمة...',
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: AppColors.textMuted,
                    ),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_query.isNotEmpty)
                          IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close_rounded, size: 20),
                          ),
                        IconButton(
                          onPressed: () => _openVoiceSearch(context),
                          icon: Icon(
                            Icons.mic_rounded,
                            color: AppColors.mint,
                            size: 22,
                          ),
                          tooltip: 'البحث الصوتي (شازام للقرآن)',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Recent Reads (last 5 ayahs side-by-side)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.menu_book_rounded,
                          size: 17,
                          color: AppColors.mint,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'آخر قراءة',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'آخر ${state.recentReads.length} آيات',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 76,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: state.recentReads.isNotEmpty
                        ? state.recentReads.length
                        : 1,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final item = state.recentReads.isNotEmpty
                          ? state.recentReads[index]
                          : RecentReadItem(
                              surahId: state.lastSurahId,
                              surahName: lastSurah?.name ?? 'سورة البقرة',
                              ayahNumber: state.lastAyahNumber,
                              page: state.lastPage,
                              readAt: DateTime.now(),
                            );
                      final isLatest = index == 0;
                      return Material(
                        color: isLatest
                            ? AppColors.heroEmerald.withValues(alpha: 0.4)
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () {
                            final targetSurah =
                                repo.getSurah(item.surahId) ?? lastSurah;
                            if (targetSurah != null) {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ReaderScreen(
                                    surah: targetSurah,
                                    initialAyahNumber: item.ayahNumber,
                                  ),
                                ),
                              );
                            }
                          },
                          child: Container(
                            width: 164,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isLatest
                                    ? AppColors.mint.withValues(alpha: 0.5)
                                    : AppColors.border,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  item.surahName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'الآية ${item.ayahNumber} • ص ${item.page}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: isLatest
                                        ? AppColors.mint
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),

                // Segmented Control: السور | الأجزاء | العلامات
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      _SegmentPill(
                        label: 'السور',
                        selected: _selectedSegment == 0,
                        onTap: () => setState(() => _selectedSegment = 0),
                      ),
                      _SegmentPill(
                        label: 'الأجزاء',
                        selected: _selectedSegment == 1,
                        onTap: () => setState(() => _selectedSegment = 1),
                      ),
                      _SegmentPill(
                        label: 'العلامات',
                        selected: _selectedSegment == 2,
                        onTap: () => setState(() => _selectedSegment = 2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),

          // Content List
          Expanded(
            child: _query.trim().length >= 2 && ayahHits.isNotEmpty
                ? ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    children: [
                      if (filteredSurahs.isNotEmpty) ...[
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'السور المطابقة',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.mint,
                            ),
                          ),
                        ),
                        ...filteredSurahs.map(
                          (s) => _SurahListTile(
                            surah: s,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ReaderScreen(surah: s),
                              ),
                            ),
                          ),
                        ),
                      ],
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'آيات مطابقة',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.gold,
                          ),
                        ),
                      ),
                      ...ayahHits.map(
                        (hit) => ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          title: Text(
                            hit.ayah.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.quranTextStyle(fontSize: 19),
                          ),
                          subtitle: Text(
                            '${hit.surah.name} • الآية ${hit.ayah.numberInSurah}',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ReaderScreen(
                                surah: hit.surah,
                                initialAyahNumber: hit.ayah.numberInSurah,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : _selectedSegment == 0
                    ? ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        itemCount: filteredSurahs.length,
                        separatorBuilder: (_, _) => Divider(
                          color: AppColors.border,
                          height: 1,
                        ),
                        itemBuilder: (context, index) {
                          final surah = filteredSurahs[index];
                          return _SurahListTile(
                            surah: surah,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ReaderScreen(
                                  surah: surah,
                                  initialAyahNumber:
                                      surah.id == state.lastSurahId
                                          ? state.lastAyahNumber
                                          : 1,
                                ),
                              ),
                            ),
                          );
                        },
                      )
                    : _selectedSegment == 1
                        ? _buildJuzList(context, state)
                        : _buildBookmarksList(context, state),
          ),
        ],
      ),
    );
  }

  Widget _buildJuzList(BuildContext context, AppState state) {
    final juzStarts = state.repository.getJuzStarts();
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      itemCount: juzStarts.length,
      separatorBuilder: (_, _) =>
          Divider(color: AppColors.border, height: 1),
      itemBuilder: (context, index) {
        final item = juzStarts[index];
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 6),
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.mintDim,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Text(
              '${item.ayah.juz}',
              style: TextStyle(
                color: AppColors.mint,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          title: Text(
            'الجزء ${item.ayah.juz}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            'يبدأ من ${item.surah.name} • الآية ${item.ayah.numberInSurah}',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
            ),
          ),
          trailing: Text(
            'ص ${item.ayah.page}',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ReaderScreen(
                surah: item.surah,
                initialAyahNumber: item.ayah.numberInSurah,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBookmarksList(BuildContext context, AppState state) {
    if (state.bookmarks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bookmark_border_rounded,
                  size: 44, color: AppColors.textMuted),
              const SizedBox(height: 12),
              const Text(
                'لا توجد علامات مرجعية بعد',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'اضغط على أيقونة العلامة بجانب أي آية أثناء القراءة لحفظها مع تصنيف وملاحظة.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    final filtered = _selectedBookmarkCategory == null
        ? state.bookmarks
        : state.bookmarks
            .where((b) => b.category == _selectedBookmarkCategory)
            .toList();

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
          child: Row(
            children: [
              ChoiceChip(
                label: Text('الكل (${state.bookmarks.length})'),
                selected: _selectedBookmarkCategory == null,
                selectedColor: AppColors.mint,
                labelStyle: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: _selectedBookmarkCategory == null
                      ? AppColors.background
                      : AppColors.textPrimary,
                ),
                onSelected: (_) =>
                    setState(() => _selectedBookmarkCategory = null),
              ),
              const SizedBox(width: 8),
              for (final cat in BookmarkCategory.values) ...[
                ChoiceChip(
                  label: Text(cat.label),
                  selected: _selectedBookmarkCategory == cat,
                  selectedColor: bookmarkCategoryColor(cat),
                  labelStyle: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _selectedBookmarkCategory == cat
                        ? AppColors.background
                        : AppColors.textPrimary,
                  ),
                  onSelected: (_) =>
                      setState(() => _selectedBookmarkCategory = cat),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    'لا توجد علامات في تصنيف «${_selectedBookmarkCategory!.label}»',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13.5,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) =>
                      Divider(color: AppColors.border, height: 1),
                  itemBuilder: (context, index) {
                    final bm = filtered[index];
                    final surah = state.repository.getSurah(bm.surahId);
                    final catColor = bookmarkCategoryColor(bm.category);
                    Ayah? ayahObj;
                    if (surah != null) {
                      for (final a in surah.ayahs) {
                        if (a.numberInSurah == bm.ayahNumber) {
                          ayahObj = a;
                          break;
                        }
                      }
                    }
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(vertical: 6),
                      leading: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: catColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          bookmarkCategoryIcon(bm.category),
                          color: catColor,
                          size: 20,
                        ),
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              bm.surahName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: catColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              bm.category.label,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: catColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'الآية ${bm.ayahNumber} • الصفحة ${bm.page}',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                          if (bm.note != null && bm.note!.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              bm.note!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textPrimary
                                    .withValues(alpha: 0.85),
                                fontSize: 12.5,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ],
                      ),
                      trailing: (surah != null && ayahObj != null)
                          ? IconButton(
                              tooltip: 'تعديل العلامة',
                              icon: Icon(
                                Icons.edit_outlined,
                                size: 19,
                                color: AppColors.textMuted,
                              ),
                              onPressed: () => showBookmarkNoteSheet(
                                context,
                                state,
                                surah: surah,
                                ayah: ayahObj!,
                              ),
                            )
                          : null,
                      onTap: surah == null
                          ? null
                          : () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ReaderScreen(
                                    surah: surah,
                                    initialAyahNumber: bm.ayahNumber,
                                  ),
                                ),
                              ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _QuickShortcutCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final VoidCallback onTap;

  const _QuickShortcutCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppColors.heroEmerald : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: selected ? AppColors.mint : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _SurahListTile extends StatelessWidget {
  final dynamic surah;
  final VoidCallback onTap;

  const _SurahListTile({required this.surah, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              alignment: Alignment.center,
              child: Text(
                '${surah.id}',
                style: TextStyle(
                  color: AppColors.mint,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    surah.name,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${surah.typeArabic} • ${surah.ayahs.length} آية',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  surah.englishName,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.mint,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'ص ${surah.startPage}',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VoiceSearchSheet extends StatefulWidget {
  const _VoiceSearchSheet();

  @override
  State<_VoiceSearchSheet> createState() => _VoiceSearchSheetState();
}

class _VoiceSearchSheetState extends State<_VoiceSearchSheet> {
  final SpeechToText _speech = SpeechToText();
  final AudioRecorder _recorder = AudioRecorder();
  WhisperLiveSession? _whisperSession;
  StreamSubscription? _whisperSub;

  bool _isListening = false;
  String _recognized = '';
  String _status = 'استمع الآن... اقرأ أي عبارة من القرآن';
  List<AyahSearchResult> _matches = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startVoiceSearch());
  }

  @override
  void dispose() {
    _whisperSub?.cancel();
    _whisperSession?.stop();
    _speech.stop();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _startVoiceSearch() async {
    final state = context.read<AppState>();
    final useTarteel =
        state.recitationEngine == RecitationEngine.tarteelWhisper &&
        state.whisperModelReady;

    setState(() {
      _isListening = true;
      _recognized = '';
      _matches = [];
      _status = useTarteel
          ? 'جاري الاستماع عبر محرك ترتيل...'
          : 'جاري الاستماع عبر المحرك المحلي...';
    });

    if (useTarteel) {
      try {
        if (!await _recorder.hasPermission()) {
          setState(() {
            _isListening = false;
            _status = 'يرجى منح صلاحية الميكروفون للبحث الصوتي';
          });
          return;
        }
        final stream = await _recorder.startStream(
          const RecordConfig(
            encoder: AudioEncoder.pcm16bits,
            sampleRate: 16000,
            numChannels: 1,
          ),
        );
        final session = await state.whisperService.startLiveSession(
          pcm16Stream: stream,
        );
        _whisperSession = session;
        _whisperSub = session.partials.listen((txt) {
          if (!mounted) return;
          _onRecognizedText(txt);
        });
      } catch (e) {
        if (mounted) {
          setState(() {
            _isListening = false;
            _status = 'تعذّر بدء البحث الصوتي: $e';
          });
        }
      }
      return;
    }

    try {
      final ok = await _speech.initialize(
        onStatus: (s) {
          if ((s == 'done' || s == 'notListening') && mounted) {
            setState(() => _isListening = false);
          }
        },
        onError: (e) {
          if (mounted) {
            setState(() {
              _isListening = false;
              _status = 'لم يتم التقاط صوت واضح (${e.errorMsg})';
            });
          }
        },
      );
      if (!ok) {
        if (mounted) {
          setState(() {
            _isListening = false;
            _status = 'التعرّف الصوتي غير متاح على الجهاز';
          });
        }
        return;
      }
      await _speech.listen(
        listenFor: const Duration(seconds: 25),
        pauseFor: const Duration(seconds: 5),
        listenOptions: SpeechListenOptions(
          localeId: 'ar-SA',
          partialResults: true,
        ),
        onResult: (res) {
          if (!mounted) return;
          _onRecognizedText(res.recognizedWords);
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isListening = false;
          _status = 'تعذّر تشغيل الميكروفون';
        });
      }
    }
  }

  void _onRecognizedText(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    final repo = context.read<AppState>().repository;
    final hits = repo.voiceSearchAyahs(clean, limit: 8);
    setState(() {
      _recognized = clean;
      _matches = hits;
      _status = hits.isNotEmpty
          ? 'تم العثور على ${hits.length} نتائج مطابقة'
          : 'جاري البحث عن الآية...';
    });
  }

  Future<void> _stopListening() async {
    setState(() => _isListening = false);
    await _speech.stop();
    await _recorder.stop();
    await _whisperSub?.cancel();
    final finalTxt = await _whisperSession?.stop();
    _whisperSession = null;
    if (finalTxt != null && finalTxt.trim().isNotEmpty && mounted) {
      _onRecognizedText(finalTxt);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.45,
      maxChildSize: 0.9,
      expand: false,
      builder: (ctx, scrollController) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.graphic_eq_rounded, color: AppColors.mint),
                      SizedBox(width: 8),
                      Text(
                        'البحث الصوتي (شازام للقرآن)',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: _isListening ? _stopListening : _startVoiceSearch,
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _isListening ? AppColors.error : AppColors.mint,
                  ),
                  child: Icon(
                    _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                    color: AppColors.background,
                    size: 32,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _status,
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.mint,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (_recognized.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  '"$_recognized"',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Expanded(
                child: _matches.isEmpty
                    ? Center(
                        child: Text(
                          'اقرأ بضع كلمات من أي آية وسأعثر عليها فوراً بإذن الله',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        itemCount: _matches.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final hit = _matches[idx];
                          return InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () {
                              Navigator.pop(ctx);
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ReaderScreen(
                                    surah: hit.surah,
                                    initialAyahNumber: hit.ayah.numberInSurah,
                                  ),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '${hit.surah.name} • الآية ${hit.ayah.numberInSurah}',
                                        style: TextStyle(
                                          color: AppColors.mint,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                      Text(
                                        'ص ${hit.ayah.page}',
                                        style: TextStyle(
                                          color: AppColors.gold,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    hit.ayah.text,
                                    style: AppTheme.quranTextStyle(fontSize: 20),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

