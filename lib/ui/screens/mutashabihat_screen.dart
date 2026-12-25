import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/data/services/mutashabihat_service.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/screens/reader_screen.dart';

class MutashabihatScreen extends StatefulWidget {
  const MutashabihatScreen({super.key});

  @override
  State<MutashabihatScreen> createState() => _MutashabihatScreenState();
}

class _MutashabihatScreenState extends State<MutashabihatScreen> {
  final TextEditingController _controller = TextEditingController();
  List<SimilarAyahMatch> _results = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runSearch('والذين آمنوا وعملوا الصالحات');
    });
  }

  void _runSearch(String query) {
    final surahs = context.read<AppState>().repository.surahs;
    setState(() {
      _results = MutashabihatService.searchByPhrase(
        surahs: surahs,
        phrase: query,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الآيات المتشابهة'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'ابحث بعبارة قرآنية لمقارنة المواضع المتشابهة وتثبيت الحفظ:',
              style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              onSubmitted: _runSearch,
              onChanged: _runSearch,
              decoration: const InputDecoration(
                hintText: 'مثال: والذين آمنوا وعملوا الصالحات...',
                prefixIcon: Icon(Icons.layers_outlined, color: AppColors.mint),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _results.isEmpty
                  ? const Center(
                      child: Text(
                        'اكتب عبارة أو كلمة قرآنية لعرض الآيات المتشابهة',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _results.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final match = _results[index];
                        final pct = (match.similarityScore * 100).round();
                        return InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ReaderScreen(
                                surah: match.surah,
                                initialAyahNumber: match.ayah.numberInSurah,
                              ),
                            ),
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(18),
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
                                      '${match.surah.name} • الآية ${match.ayah.numberInSurah}',
                                      style: const TextStyle(
                                        color: AppColors.mint,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Text(
                                      'تطابق $pct%',
                                      style: const TextStyle(
                                        color: AppColors.gold,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  match.ayah.text,
                                  style: AppTheme.quranTextStyle(fontSize: 21),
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
      ),
    );
  }
}
