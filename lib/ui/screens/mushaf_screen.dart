import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/screens/reader_screen.dart';

class MushafScreen extends StatefulWidget {
  const MushafScreen({super.key});

  @override
  State<MushafScreen> createState() => _MushafScreenState();
}

class _MushafScreenState extends State<MushafScreen> {
  final TextEditingController _searchController = TextEditingController();
  int _selectedSegment = 0; // 0 = السور, 1 = الأجزاء, 2 = العلامات
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
                const Text(
                  'المصحف',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'مصحف المدينة • برواية حفص عن عاصم',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),

                // Search Bar
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'ابحث عن سورة أو آية أو كلمة...',
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: AppColors.textMuted,
                    ),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close_rounded, size: 20),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 14),

                // Quick Cards Row
                Row(
                  children: [
                    Expanded(
                      child: _QuickShortcutCard(
                        title: 'آخر قراءة',
                        subtitle:
                            '${lastSurah?.name ?? 'سورة البقرة'} • ${state.lastAyahNumber}',
                        icon: Icons.menu_book_rounded,
                        iconColor: AppColors.mint,
                        iconBg: AppColors.mintDim,
                        onTap: () {
                          if (lastSurah != null) {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ReaderScreen(
                                  surah: lastSurah,
                                  initialAyahNumber: state.lastAyahNumber,
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _QuickShortcutCard(
                        title: 'التلاوات',
                        subtitle: '${repo.reciters.length} قرّاء',
                        icon: Icons.headphones_outlined,
                        iconColor: AppColors.gold,
                        iconBg: AppColors.goldDim,
                        onTap: () => _showRecitersSheet(context, state),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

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
                        const Padding(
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
                      const Padding(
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
                            style: const TextStyle(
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
                        separatorBuilder: (_, _) => const Divider(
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
          const Divider(color: AppColors.border, height: 1),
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
              style: const TextStyle(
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
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
            ),
          ),
          trailing: Text(
            'ص ${item.ayah.page}',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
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
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bookmark_border_rounded,
                  size: 44, color: AppColors.textMuted),
              SizedBox(height: 12),
              Text(
                'لا توجد علامات مرجعية بعد',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 6),
              Text(
                'اضغط على أيقونة العلامة بجانب أي آية أثناء القراءة لحفظها هنا.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      itemCount: state.bookmarks.length,
      separatorBuilder: (_, _) =>
          const Divider(color: AppColors.border, height: 1),
      itemBuilder: (context, index) {
        final bm = state.bookmarks[index];
        final surah = state.repository.getSurah(bm.surahId);
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 6),
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.goldDim,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.bookmark_rounded, color: AppColors.gold),
          ),
          title: Text(
            bm.surahName,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            'الآية ${bm.ayahNumber} • الصفحة ${bm.page}',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
          ),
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
    );
  }

  void _showRecitersSheet(BuildContext context, AppState state) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'اختر القارئ المفضل (10 قرّاء)',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            ...state.repository.reciters.map((r) {
              final selected = r.id == state.selectedReciterId;
              return ListTile(
                leading: Icon(
                  selected ? Icons.check_circle_rounded : Icons.headphones,
                  color: selected ? AppColors.mint : AppColors.gold,
                ),
                title: Text(
                  r.nameAr,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${r.nameEn} • ${r.style}',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
                onTap: () {
                  state.setReciter(r.id);
                  Navigator.pop(ctx);
                },
              );
            }),
          ],
        );
      },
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
                      style: const TextStyle(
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
                style: const TextStyle(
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
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${surah.typeArabic} • ${surah.ayahs.length} آية',
                    style: const TextStyle(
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
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.mint,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'ص ${surah.startPage}',
                  style: const TextStyle(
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
