import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/screens/reader_screen.dart';

class ReviewScreen extends StatelessWidget {
  const ReviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          const Text(
            'المراجعة',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'أخطاؤك محفوظة هنا لتتدرب عليها',
            style: TextStyle(
              fontSize: 13.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 18),

          // 3 Counter Cards
          Row(
            children: [
              Expanded(
                child: _ReviewCountCard(
                  count: state.wrongWordsCount,
                  label: 'كلمات خاطئة',
                  color: AppColors.error,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ReviewCountCard(
                  count: state.missedWordsCount,
                  label: 'كلمات منسية',
                  color: AppColors.gold,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ReviewCountCard(
                  count: state.mistakeAyahsCount,
                  label: 'آيات',
                  color: AppColors.mint,
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),

          if (state.mistakes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
              child: Column(
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Icon(
                      Icons.check_circle_outline_rounded,
                      color: AppColors.mint,
                      size: 34,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'لا توجد أخطاء بعد',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'سمّع وردك بالضغط على زر الميكروفون، وستُحفظ هنا الكلمات الخاطئة والمنسية تلقائياً.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.6,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: () {
                      final surah = state.lastSurah;
                      if (surah != null) {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ReaderScreen(
                              surah: surah,
                              initialAyahNumber: state.lastAyahNumber,
                              initialMode: ReaderMode.reciteAi,
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.mic_rounded, size: 20),
                    label: const Text(
                      'ابدأ التسميع',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.mint,
                      foregroundColor: AppColors.background,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ...state.mistakes.map((m) {
              final isMissed = m.type == MistakeType.missedWord;
              final badgeColor = isMissed ? AppColors.gold : AppColors.error;
              final badgeLabel = isMissed ? 'كلمة منسية' : 'كلمة خاطئة';

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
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
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${m.surahName} • الآية ${m.ayahNumber}',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: badgeColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      m.expectedWord,
                      style: AppTheme.quranTextStyle(fontSize: 24),
                    ),
                    if (m.spokenWord != null && m.spokenWord!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'ما تم سماعه: ${m.spokenWord}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton.icon(
                          onPressed: () {
                            final surah = state.repository.getSurah(m.surahId);
                            if (surah != null) {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ReaderScreen(
                                    surah: surah,
                                    initialAyahNumber: m.ayahNumber,
                                    initialMode: ReaderMode.reciteAi,
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.mic_none_rounded, size: 18),
                          label: const Text('تدرّب'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonalIcon(
                          onPressed: () => state.resolveMistake(m.id),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text('تم الإتقان'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _ReviewCountCard extends StatelessWidget {
  final int count;
  final String label;
  final Color color;

  const _ReviewCountCard({
    required this.count,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Text(
            '$count',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
