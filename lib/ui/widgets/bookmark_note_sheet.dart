import 'package:flutter/material.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/state/app_state.dart';

Color bookmarkCategoryColor(BookmarkCategory category) {
  return switch (category) {
    BookmarkCategory.hifz => AppColors.mint,
    BookmarkCategory.review => AppColors.warningYellow,
    BookmarkCategory.tadabbur => const Color(0xFF64B5F6),
    BookmarkCategory.wird => AppColors.gold,
  };
}

IconData bookmarkCategoryIcon(BookmarkCategory category) {
  return switch (category) {
    BookmarkCategory.hifz => Icons.psychology_outlined,
    BookmarkCategory.review => Icons.replay_rounded,
    BookmarkCategory.tadabbur => Icons.lightbulb_outline_rounded,
    BookmarkCategory.wird => Icons.bookmark_rounded,
  };
}

Future<void> showBookmarkNoteSheet(
  BuildContext context,
  AppState state, {
  required Surah surah,
  required Ayah ayah,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _BookmarkNoteSheet(
      state: state,
      surah: surah,
      ayah: ayah,
    ),
  );
}

class _BookmarkNoteSheet extends StatefulWidget {
  final AppState state;
  final Surah surah;
  final Ayah ayah;

  const _BookmarkNoteSheet({
    required this.state,
    required this.surah,
    required this.ayah,
  });

  @override
  State<_BookmarkNoteSheet> createState() => _BookmarkNoteSheetState();
}

class _BookmarkNoteSheetState extends State<_BookmarkNoteSheet> {
  late BookmarkCategory _selectedCategory;
  late TextEditingController _noteController;
  BookmarkItem? _existing;

  @override
  void initState() {
    super.initState();
    _existing = widget.state.getBookmark(
      widget.surah.id,
      widget.ayah.numberInSurah,
    );
    _selectedCategory = _existing?.category ?? BookmarkCategory.wird;
    _noteController = TextEditingController(text: _existing?.note ?? '');
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(
                  Icons.bookmark_add_outlined,
                  color: bookmarkCategoryColor(_selectedCategory),
                  size: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _existing != null
                        ? 'تعديل العلامة والملاحظة'
                        : 'إضافة علامة وملاحظة',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Text(
                  '${widget.surah.name} • ${widget.ayah.numberInSurah}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'التصنيف',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: BookmarkCategory.values.map((cat) {
                final selected = _selectedCategory == cat;
                final color = bookmarkCategoryColor(cat);
                return ChoiceChip(
                  avatar: Icon(
                    bookmarkCategoryIcon(cat),
                    size: 16,
                    color: selected ? AppColors.background : color,
                  ),
                  label: Text(cat.label),
                  selected: selected,
                  selectedColor: color,
                  backgroundColor: AppColors.surfaceElevated,
                  side: BorderSide(
                    color: selected ? color : AppColors.border,
                  ),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? AppColors.background
                        : AppColors.textPrimary,
                  ),
                  onSelected: (_) => setState(() => _selectedCategory = cat),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Text(
              'ملاحظة أو خاطرة شخصية (اختياري)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _noteController,
              maxLines: 3,
              textDirection: TextDirection.rtl,
              decoration: const InputDecoration(
                hintText: 'اكتب فائدة، متشابه، أو تذكير للمراجعة...',
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                if (_existing != null) ...[
                  OutlinedButton.icon(
                    onPressed: () async {
                      await widget.state.removeBookmark(
                        widget.surah.id,
                        widget.ayah.numberInSurah,
                      );
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.error,
                      size: 18,
                    ),
                    label: Text(
                      'حذف',
                      style: TextStyle(color: AppColors.error),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () async {
                      await widget.state.saveBookmark(
                        surah: widget.surah,
                        ayah: widget.ayah,
                        category: _selectedCategory,
                        note: _noteController.text,
                      );
                      if (context.mounted) {
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'تم حفظ العلامة (${_selectedCategory.label})',
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.check_rounded, size: 19),
                    label: const Text('حفظ العلامة'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.mint,
                      foregroundColor: AppColors.background,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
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
