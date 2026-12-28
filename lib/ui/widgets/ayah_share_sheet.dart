import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:share_plus/share_plus.dart';

enum _ShareCardTemplate {
  emerald,
  paper,
  midnightGold;

  String get label => switch (this) {
        _ShareCardTemplate.emerald => 'زمردي',
        _ShareCardTemplate.paper => 'ورقي دافئ',
        _ShareCardTemplate.midnightGold => 'ذهبي ليلي',
      };

  List<Color> get gradient => switch (this) {
        _ShareCardTemplate.emerald => const [
            Color(0xFF0E2920),
            Color(0xFF164232),
            Color(0xFF0D211A),
          ],
        _ShareCardTemplate.paper => const [
            Color(0xFFFAF6EC),
            Color(0xFFF1E9D8),
            Color(0xFFEAE0CA),
          ],
        _ShareCardTemplate.midnightGold => const [
            Color(0xFF14161D),
            Color(0xFF1F222E),
            Color(0xFF111319),
          ],
      };

  Color get textColor => switch (this) {
        _ShareCardTemplate.paper => const Color(0xFF1E2621),
        _ => const Color(0xFFF5F6F0),
      };

  Color get accentColor => switch (this) {
        _ShareCardTemplate.emerald => const Color(0xFF8ED8B5),
        _ShareCardTemplate.paper => const Color(0xFF1B5E43),
        _ShareCardTemplate.midnightGold => const Color(0xFFE2B96F),
      };

  Color get secondaryTextColor => switch (this) {
        _ShareCardTemplate.paper => const Color(0xFF5A655D),
        _ => const Color(0xFFB5C1BA),
      };
}

Future<void> showAyahShareSheet(
  BuildContext context,
  AppState state, {
  required Surah surah,
  required Ayah ayah,
  String? tafsirSnippet,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _AyahShareSheet(
      state: state,
      surah: surah,
      ayah: ayah,
      initialTafsir: tafsirSnippet,
    ),
  );
}

class _AyahShareSheet extends StatefulWidget {
  final AppState state;
  final Surah surah;
  final Ayah ayah;
  final String? initialTafsir;

  const _AyahShareSheet({
    required this.state,
    required this.surah,
    required this.ayah,
    this.initialTafsir,
  });

  @override
  State<_AyahShareSheet> createState() => _AyahShareSheetState();
}

class _AyahShareSheetState extends State<_AyahShareSheet> {
  final GlobalKey _cardKey = GlobalKey();
  _ShareCardTemplate _template = _ShareCardTemplate.emerald;
  bool _includeTafsir = true;
  bool _isSharing = false;
  String? _tafsirText;

  @override
  void initState() {
    super.initState();
    _tafsirText = widget.initialTafsir;
    if (_tafsirText == null) {
      _loadTafsir();
    }
  }

  Future<void> _loadTafsir() async {
    final text = await widget.state.getAyahTafsir(
      surahId: widget.surah.id,
      ayahNumber: widget.ayah.numberInSurah,
    );
    if (mounted && text != null && text.trim().isNotEmpty) {
      setState(() => _tafsirText = text.trim());
    }
  }

  String _shortTafsir(String raw) {
    final clean = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= 180) return clean;
    return '${clean.substring(0, 180).trim()}…';
  }

  Future<void> _shareImage() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      final boundary = _cardKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final bytes = byteData.buffer.asUint8List();
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/quran_ai_${widget.surah.id}_${widget.ayah.numberInSurah}.png',
      );
      await file.writeAsBytes(bytes, flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: '${widget.surah.name} • الآية ${widget.ayah.numberInSurah}',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر مشاركة الصورة: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  void _copyText(String ayahText) {
    final buf = StringBuffer()
      ..writeln('$ayahText ﴿${widget.ayah.numberInSurah}﴾')
      ..writeln('— ${widget.surah.name} (${widget.state.riwayah.label})');
    if (_includeTafsir && _tafsirText != null && _tafsirText!.isNotEmpty) {
      buf.writeln();
      buf.writeln(_shortTafsir(_tafsirText!));
    }
    Clipboard.setData(ClipboardData(text: buf.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ نص الآية')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ayahText = widget.state.repository.getAyahText(
      widget.surah.id,
      widget.ayah,
      widget.state.riwayah,
    );
    final hasTafsir = _tafsirText != null && _tafsirText!.isNotEmpty;

    return SafeArea(
      top: false,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.5,
        maxChildSize: 0.94,
        builder: (context, scrollController) {
          return ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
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
                  Icon(Icons.auto_awesome_rounded,
                      color: AppColors.mint, size: 22),
                  const SizedBox(width: 8),
                  Text(
                    'مشاركة الآية كبطاقة',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Rendered share card preview
              RepaintBoundary(
                key: _cardKey,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 28,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: _template.gradient,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: _template.accentColor.withValues(alpha: 0.35),
                      width: 1.5,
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
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  _template.accentColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: _template.accentColor
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              '${widget.surah.name} • آية ${widget.ayah.numberInSurah}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _template.accentColor,
                              ),
                            ),
                          ),
                          Text(
                            widget.state.riwayah.label,
                            style: TextStyle(
                              fontSize: 11,
                              color: _template.secondaryTextColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Text(
                        '$ayahText ﴿${widget.ayah.numberInSurah}﴾',
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.rtl,
                        style: AppTheme.quranTextStyle(
                          fontSize: ayahText.length > 180 ? 20 : 25,
                          color: _template.textColor,
                        ).copyWith(height: 2.05),
                      ),
                      if (_includeTafsir && hasTafsir) ...[
                        const SizedBox(height: 18),
                        Divider(
                          color: _template.accentColor.withValues(alpha: 0.25),
                          height: 1,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _shortTafsir(_tafsirText!),
                          textAlign: TextAlign.center,
                          textDirection: TextDirection.rtl,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.65,
                            color: _template.secondaryTextColor,
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.menu_book_rounded,
                            size: 14,
                            color: _template.accentColor.withValues(alpha: 0.8),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Quran AI',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color:
                                  _template.accentColor.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Template selector
              Text(
                'اختر التصميم',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _ShareCardTemplate.values.map((tpl) {
                  final selected = _template == tpl;
                  return ChoiceChip(
                    label: Text(tpl.label),
                    selected: selected,
                    selectedColor: AppColors.mint,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? AppColors.background
                          : AppColors.textPrimary,
                    ),
                    onSelected: (_) => setState(() => _template = tpl),
                  );
                }).toList(),
              ),
              if (hasTafsir) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _includeTafsir,
                  activeThumbColor: AppColors.mint,
                  title: const Text(
                    'إظهار التفسير المختصر في البطاقة',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  onChanged: (v) => setState(() => _includeTafsir = v),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _copyText(ayahText),
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('نسخ النص'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _isSharing ? null : _shareImage,
                      icon: _isSharing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.share_rounded, size: 19),
                      label: Text(
                        _isSharing ? 'جاري التجهيز...' : 'مشاركة كصورة',
                      ),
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
          );
        },
      ),
    );
  }
}
