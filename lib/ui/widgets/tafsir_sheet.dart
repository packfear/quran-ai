import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/data/services/tafsir_service.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/widgets/ayah_share_sheet.dart';
import 'package:quran_ai/ui/widgets/bookmark_note_sheet.dart';

Future<void> showTafsirBottomSheet(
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
    builder: (_) => ChangeNotifierProvider.value(
      value: state,
      child: _TafsirBottomSheet(
        surah: surah,
        initialAyah: ayah,
      ),
    ),
  );
}

class _TafsirBottomSheet extends StatefulWidget {
  final Surah surah;
  final Ayah initialAyah;

  const _TafsirBottomSheet({
    required this.surah,
    required this.initialAyah,
  });

  @override
  State<_TafsirBottomSheet> createState() => _TafsirBottomSheetState();
}

class _TafsirBottomSheetState extends State<_TafsirBottomSheet> {
  late int _ayahIndex;
  bool _showManager = false;
  String? _loadedKey;
  Future<String?>? _tafsirFuture;

  @override
  void initState() {
    super.initState();
    final idx = widget.surah.ayahs.indexWhere(
      (a) => a.numberInSurah == widget.initialAyah.numberInSurah,
    );
    _ayahIndex = idx >= 0 ? idx : 0;
  }

  Ayah get _currentAyah => widget.surah.ayahs[_ayahIndex];

  Future<String?> _ensureTafsirFuture(AppState state, String activeTafsirId) {
    final key = '$activeTafsirId:${widget.surah.id}:${_currentAyah.numberInSurah}';
    if (_loadedKey != key || _tafsirFuture == null) {
      _loadedKey = key;
      _tafsirFuture = state.getAyahTafsir(
        surahId: widget.surah.id,
        ayahNumber: _currentAyah.numberInSurah,
        tafsirId: activeTafsirId,
      );
    }
    return _tafsirFuture!;
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final downloadedEditions = TafsirService.catalog
        .where((e) => state.downloadedTafsirIds.contains(e.id))
        .toList();
    final hasAnyDownloaded = downloadedEditions.isNotEmpty;
    final ayahText = state.repository.getAyahText(
      widget.surah.id,
      _currentAyah,
      state.riwayah,
    );

    final activeTafsirId = state.downloadedTafsirIds.contains(state.selectedTafsirId)
        ? state.selectedTafsirId
        : (hasAnyDownloaded ? downloadedEditions.first.id : state.selectedTafsirId);

    final showDownloadList = !hasAnyDownloaded || _showManager;

    return SafeArea(
      top: false,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (context, scrollController) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
            child: Column(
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
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.menu_book_rounded, color: AppColors.mint, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'تفسير ${widget.surah.name} • الآية ${_currentAyah.numberInSurah}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () =>
                          setState(() => _showManager = !_showManager),
                      icon: Icon(
                        showDownloadList && hasAnyDownloaded
                            ? Icons.article_outlined
                            : Icons.download_for_offline_outlined,
                        size: 17,
                      ),
                      label: Text(
                        showDownloadList && hasAnyDownloaded
                            ? 'عرض التفسير'
                            : 'تحميل تفاسير',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: showDownloadList
                      ? _buildDownloadManager(
                          context,
                          state,
                          scrollController,
                          ayahText: ayahText,
                        )
                      : FutureBuilder<String?>(
                          key: ValueKey(
                            '$activeTafsirId:${widget.surah.id}:${_currentAyah.numberInSurah}',
                          ),
                          future: _ensureTafsirFuture(state, activeTafsirId),
                          builder: (context, snapshot) {
                            final ayahAndChips = <Widget>[
                              _buildAyahPreviewCard(state, ayahText),
                              if (hasAnyDownloaded) ...[
                                const SizedBox(height: 10),
                                _buildEditionChips(
                                  state,
                                  downloadedEditions,
                                  activeTafsirId,
                                ),
                              ],
                              const SizedBox(height: 12),
                            ];

                            if (snapshot.connectionState ==
                                ConnectionState.waiting) {
                              return ListView(
                                controller: scrollController,
                                children: [
                                  ...ayahAndChips,
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 40),
                                    child: Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  ),
                                ],
                              );
                            }
                            final tafsirText = snapshot.data;
                            if (tafsirText == null ||
                                tafsirText.trim().isEmpty) {
                              return ListView(
                                controller: scrollController,
                                children: [
                                  ...ayahAndChips,
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 24,
                                    ),
                                    child: Center(
                                      child: Text(
                                        'لم يتم العثور على تفسير لهذه الآية في المصدر المحدد.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                Expanded(
                                  child: SingleChildScrollView(
                                    controller: scrollController,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        ...ayahAndChips,
                                        SelectableText(
                                          tafsirText,
                                          textDirection: TextDirection.rtl,
                                          style: TextStyle(
                                            fontSize: 15.5,
                                            height: 1.75,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Flexible(
                                      child: OutlinedButton.icon(
                                        onPressed: _ayahIndex > 0
                                            ? () => setState(() => _ayahIndex--)
                                            : null,
                                        icon: const Icon(
                                          Icons.chevron_left_rounded,
                                          size: 17,
                                        ),
                                        label: const Text(
                                          'السابقة',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 8,
                                          ),
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          textStyle: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: OutlinedButton.icon(
                                        onPressed: _ayahIndex <
                                                widget.surah.ayahs.length - 1
                                            ? () => setState(() => _ayahIndex++)
                                            : null,
                                        icon: const Icon(
                                          Icons.chevron_right_rounded,
                                          size: 17,
                                        ),
                                        label: const Text(
                                          'التالية',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 8,
                                          ),
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          textStyle: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    IconButton(
                                      tooltip: 'علامة وملاحظة',
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.all(6),
                                      constraints: const BoxConstraints(
                                        minWidth: 36,
                                        minHeight: 36,
                                      ),
                                      iconSize: 20,
                                      onPressed: () => showBookmarkNoteSheet(
                                        context,
                                        state,
                                        surah: widget.surah,
                                        ayah: _currentAyah,
                                      ),
                                      icon: Icon(
                                        state.isBookmarked(
                                          widget.surah.id,
                                          _currentAyah.numberInSurah,
                                        )
                                            ? Icons.bookmark_rounded
                                            : Icons.bookmark_add_outlined,
                                        color: AppColors.gold,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'مشاركة كبطاقة',
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.all(6),
                                      constraints: const BoxConstraints(
                                        minWidth: 36,
                                        minHeight: 36,
                                      ),
                                      iconSize: 20,
                                      onPressed: () => showAyahShareSheet(
                                        context,
                                        state,
                                        surah: widget.surah,
                                        ayah: _currentAyah,
                                        tafsirSnippet: tafsirText,
                                      ),
                                      icon: Icon(
                                        Icons.ios_share_rounded,
                                        color: AppColors.mint,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'نسخ التفسير',
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.all(6),
                                      constraints: const BoxConstraints(
                                        minWidth: 36,
                                        minHeight: 36,
                                      ),
                                      iconSize: 20,
                                      onPressed: () {
                                        Clipboard.setData(
                                          ClipboardData(text: tafsirText),
                                        );
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text('تم نسخ التفسير'),
                                          ),
                                        );
                                      },
                                      icon: Icon(
                                        Icons.copy_rounded,
                                        color: AppColors.mint,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildAyahPreviewCard(AppState state, String ayahText) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        '$ayahText ﴿${_currentAyah.numberInSurah}﴾',
        textAlign: TextAlign.right,
        textDirection: TextDirection.rtl,
        style: AppTheme.quranTextStyle(
          fontSize: (state.quranFontSize - 3).clamp(18, 24),
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget _buildEditionChips(
    AppState state,
    List<TafsirEdition> downloadedEditions,
    String activeTafsirId,
  ) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: downloadedEditions.map((edition) {
          final selected = edition.id == activeTafsirId;
          return Padding(
            padding: const EdgeInsets.only(left: 8),
            child: ChoiceChip(
              label: Text(edition.nameAr),
              selected: selected,
              selectedColor: AppColors.mint,
              labelStyle: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: selected ? AppColors.background : AppColors.textPrimary,
              ),
              onSelected: (_) {
                state.setSelectedTafsir(edition.id);
                if (_showManager) {
                  setState(() => _showManager = false);
                }
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDownloadManager(
    BuildContext context,
    AppState state,
    ScrollController scrollController, {
    required String ayahText,
  }) {
    return ListView(
      controller: scrollController,
      children: [
        _buildAyahPreviewCard(state, ayahText),
        const SizedBox(height: 12),
        if (state.downloadedTafsirIds.isEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.mint.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.mint.withValues(alpha: 0.35)),
            ),
            child: const Text(
              'قم بتحميل أحد التفاسير أدناه ليعمل معك فوراً وبدون إنترنت عند الضغط المطول على رقم أي آية.',
              style: TextStyle(fontSize: 13, height: 1.45),
            ),
          ),
        if (state.tafsirError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              state.tafsirError!,
              style: TextStyle(color: AppColors.error, fontSize: 12.5),
            ),
          ),
        for (final edition in TafsirService.catalog)
          _TafsirEditionTile(
            edition: edition,
            isDownloaded: state.downloadedTafsirIds.contains(edition.id),
            isDownloading: state.downloadingTafsirId == edition.id,
            anyDownloading: state.downloadingTafsirId != null,
            progress: state.tafsirDownloadProgress,
            onDownload: () => state.downloadTafsir(edition.id),
            onDelete: () => state.deleteTafsir(edition.id),
          ),
      ],
    );
  }
}

class _TafsirEditionTile extends StatelessWidget {
  final TafsirEdition edition;
  final bool isDownloaded;
  final bool isDownloading;
  final bool anyDownloading;
  final double progress;
  final VoidCallback onDownload;
  final VoidCallback onDelete;

  const _TafsirEditionTile({
    required this.edition,
    required this.isDownloaded,
    required this.isDownloading,
    required this.anyDownloading,
    required this.progress,
    required this.onDownload,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDownloaded
              ? AppColors.mint.withValues(alpha: 0.45)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${edition.nameAr} (${edition.approxSizeLabel})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${edition.authorAr} • ${edition.descriptionAr}',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isDownloaded)
                IconButton(
                  tooltip: 'حذف التفسير',
                  onPressed: onDelete,
                  icon: Icon(Icons.delete_outline_rounded, color: AppColors.error),
                )
              else
                FilledButton.icon(
                  onPressed: anyDownloading ? null : onDownload,
                  icon: const Icon(Icons.download_rounded, size: 17),
                  label: const Text('تحميل'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.mint,
                    foregroundColor: AppColors.background,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
            ],
          ),
          if (isDownloading) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progress > 0 ? progress : null,
              backgroundColor: AppColors.surface,
              color: AppColors.mint,
            ),
            const SizedBox(height: 4),
            Text(
              'جاري التحميل... ${(progress * 100).round()}%',
              style: TextStyle(fontSize: 11.5, color: AppColors.mint),
            ),
          ],
        ],
      ),
    );
  }
}
