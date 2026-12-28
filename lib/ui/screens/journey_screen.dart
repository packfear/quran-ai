import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/screens/reader_screen.dart';

class JourneyScreen extends StatelessWidget {
  const JourneyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final remainingMinutes =
        (state.dailyGoalMinutes - state.todayMinutes).clamp(0, 999);
    final goalProgress = state.dailyGoalMinutes > 0
        ? (state.todayMinutes / state.dailyGoalMinutes).clamp(0.0, 1.0)
        : 0.0;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          Text(
            'رحلتي',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'قليلٌ دائم خيرٌ من كثيرٍ منقطع',
            style: TextStyle(
              fontSize: 13.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 18),

          // Streak Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: AppColors.mint.withValues(alpha: 0.28),
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: AppColors.goldDim,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.gold.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Icon(
                        Icons.local_fire_department_rounded,
                        color: AppColors.gold,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'السلسلة الحالية',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                '${state.currentStreak}',
                                style: TextStyle(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.mint,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'يوم',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            'أفضل سلسلة: ${state.bestStreak}',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _WeekDayCircles(dailyMinutes: state.dailyActivityMinutes),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Daily Goal Ring Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 82,
                  height: 82,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: goalProgress,
                        strokeWidth: 8,
                        backgroundColor: AppColors.surfaceElevated,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(AppColors.mint),
                        strokeCap: StrokeCap.round,
                      ),
                      Center(
                        child: Text(
                          '${state.todayMinutes}',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'هدف اليوم',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${state.todayMinutes} / ${state.dailyGoalMinutes} دقيقة',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        remainingMinutes > 0
                            ? 'بقي $remainingMinutes دقيقة لإتمام وردك'
                            : 'أتممت هدفك اليومي، بارك الله فيك!',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.mint,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Smart Goals Section
          _SmartGoalsSection(state: state),
          const SizedBox(height: 14),

          // 17-week Activity Heatmap
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'سجلّ النشاط',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'آخر 17 أسبوعاً',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                _ActivityHeatmap(dailyMinutes: state.dailyActivityMinutes),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      'أقل',
                      style:
                          TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                    const SizedBox(width: 6),
                    for (final c in AppColors.isDark
                        ? [
                            AppColors.surfaceElevated,
                            const Color(0xFF284839),
                            const Color(0xFF498468),
                            AppColors.mint,
                          ]
                        : [
                            AppColors.surfaceElevated,
                            const Color(0xFFC8E4D5),
                            const Color(0xFF6FAF8E),
                            AppColors.mint,
                          ])
                      Container(
                        width: 12,
                        height: 12,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: c,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    const SizedBox(width: 6),
                    Text(
                      'أكثر',
                      style:
                          TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 7-day Bar Chart
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'وقت التلاوة',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'بالدقائق — آخر 7 أيام',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                _SevenDayBarChart(dailyMinutes: state.dailyActivityMinutes),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Weekly Accuracy Trend Chart
          _WeeklyAccuracyCard(history: state.weeklyAccuracyHistory),
          const SizedBox(height: 14),

          // Top Mistake Surahs Card
          _TopMistakesCard(state: state),
          const SizedBox(height: 14),

          // 4 Summary Cards
          Row(
            children: [
              Expanded(
                child: _JourneyMetricCard(
                  icon: Icons.timer_outlined,
                  iconColor: AppColors.mint,
                  iconBg: AppColors.mintDim,
                  value: '${state.totalMinutes} د',
                  label: 'إجمالي الوقت',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _JourneyMetricCard(
                  icon: Icons.calendar_today_outlined,
                  iconColor: AppColors.textSecondary,
                  iconBg: AppColors.surfaceElevated,
                  value: '${state.activeDaysCount}',
                  label: 'أيام النشاط',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _JourneyMetricCard(
                  icon: Icons.check_circle_rounded,
                  iconColor: AppColors.mint,
                  iconBg: AppColors.mintDim,
                  value: '${state.correctWordsCount}',
                  label: 'كلمات صحيحة',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _JourneyMetricCard(
                  icon: Icons.track_changes_rounded,
                  iconColor: AppColors.gold,
                  iconBg: AppColors.goldDim,
                  value: state.hasAccuracyData
                      ? '${state.accuracyPercent.round()}%'
                      : '—',
                  label: 'الدقة',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WeekDayCircles extends StatelessWidget {
  final Map<String, int> dailyMinutes;

  const _WeekDayCircles({required this.dailyMinutes});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    // Arabic single-letter abbreviations for Sat..Fri
    const labels = ['س', 'ح', 'ن', 'ث', 'ر', 'خ', 'ج'];
    // Map Dart weekday (Mon=1..Sun=7) to Sat-first index (Sat=0, Sun=1, Mon=2..Fri=6)
    final todaySatIdx = (now.weekday + 1) % 7;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: List.generate(7, (idx) {
        final diff = idx - todaySatIdx;
        final day = now.add(Duration(days: diff));
        final key =
            '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
        final active = (dailyMinutes[key] ?? 0) > 0;
        final isToday = diff == 0;

        return Column(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active ? AppColors.heroEmeraldLight : Colors.transparent,
                border: Border.all(
                  color: active || isToday
                      ? AppColors.mint
                      : AppColors.border,
                ),
              ),
              child: active
                  ? Icon(Icons.check_rounded,
                      color: AppColors.textPrimary, size: 18)
                  : null,
            ),
            const SizedBox(height: 6),
            Text(
              labels[idx],
              style: TextStyle(
                fontSize: 12,
                color: isToday ? AppColors.mint : AppColors.textSecondary,
                fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ],
        );
      }),
    );
  }
}

class _ActivityHeatmap extends StatelessWidget {
  final Map<String, int> dailyMinutes;

  const _ActivityHeatmap({required this.dailyMinutes});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    const totalWeeks = 17;
    const daysPerWeek = 7;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cellSize =
            ((constraints.maxWidth - (totalWeeks - 1) * 4) / totalWeeks)
                .clamp(10.0, 16.0);
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(totalWeeks, (weekIdx) {
            return Column(
              children: List.generate(daysPerWeek, (dayIdx) {
                final daysAgo =
                    (totalWeeks - 1 - weekIdx) * 7 + (daysPerWeek - 1 - dayIdx);
                final date = now.subtract(Duration(days: daysAgo));
                final key =
                    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
                final mins = dailyMinutes[key] ?? 0;

                Color color;
                if (mins <= 0) {
                  color = AppColors.surfaceElevated;
                } else if (mins < 5) {
                  color = AppColors.isDark
                      ? const Color(0xFF3E6352)
                      : const Color(0xFFC8E4D5);
                } else if (mins < 10) {
                  color = AppColors.isDark
                      ? const Color(0xFF5FA383)
                      : const Color(0xFF6FAF8E);
                } else {
                  color = AppColors.mint;
                }

                final tooltipText = mins > 0
                    ? '$key: $mins دقيقة'
                    : '$key: لا يوجد نشاط';

                return Tooltip(
                  message: tooltipText,
                  triggerMode: TooltipTriggerMode.tap,
                  child: Container(
                    width: cellSize,
                    height: cellSize,
                    margin: const EdgeInsets.only(bottom: 4),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(3.5),
                    ),
                  ),
                );
              }),
            );
          }),
        );
      },
    );
  }
}

class _SevenDayBarChart extends StatelessWidget {
  final Map<String, int> dailyMinutes;

  const _SevenDayBarChart({required this.dailyMinutes});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    const labels = ['س', 'ح', 'ن', 'ث', 'ر', 'خ', 'ج'];
    final todaySatIdx = (now.weekday + 1) % 7;

    final values = List<int>.generate(7, (idx) {
      final diff = idx - todaySatIdx;
      final day = now.add(Duration(days: diff));
      final key =
          '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
      return dailyMinutes[key] ?? 0;
    });

    final maxVal =
        values.fold<int>(4, (prev, el) => el > prev ? el : prev).toDouble();

    return SizedBox(
      height: 120,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(7, (idx) {
          final val = values[idx];
          final barHeight = val == 0 ? 6.0 : (val / maxVal) * 76.0 + 12.0;
          final isToday = idx == todaySatIdx;

          return Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                '$val',
                style: TextStyle(
                  fontSize: 11.5,
                  color: val > 0 ? AppColors.textPrimary : AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: 24,
                height: barHeight,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  gradient: val > 0
                      ? LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [AppColors.mint, AppColors.gold],
                        )
                      : null,
                  color: val == 0 ? AppColors.surfaceElevated : null,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                labels[idx],
                style: TextStyle(
                  fontSize: 12,
                  color: isToday ? AppColors.mint : AppColors.textSecondary,
                  fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _JourneyMetricCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String value;
  final String label;

  const _JourneyMetricCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(height: 14),
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SmartGoalsSection extends StatelessWidget {
  final AppState state;

  const _SmartGoalsSection({required this.state});

  void _showAddGoalDialog(BuildContext context) {
    final surahs = state.repository.surahs;
    final defaultSurahId = state.lastSurahId;
    final initialSurah = state.repository.getSurah(defaultSurahId) ??
        (surahs.isNotEmpty ? surahs.first : null);

    final titleCtrl = TextEditingController();
    final ayahCountCtrl = TextEditingController(text: '10');
    final startAyahCtrl = TextEditingController(text: '1');
    final endAyahCtrl = TextEditingController(
      text: '${initialSurah?.ayahs.length ?? 10}',
    );

    var category = SmartGoalCategory.read;
    var frequency = SmartGoalFrequency.daily;
    // 0 = surah range (from/to), 1 = juz, 2 = general count
    var scopeMode = initialSurah != null ? 0 : 2;
    int? targetSurahId = initialSurah?.id;
    int targetJuz = 30;
    String? errorMsg;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final selectedSurah = targetSurahId != null
                ? state.repository.getSurah(targetSurahId!)
                : null;
            final maxAyah = selectedSurah?.ayahs.length ?? 1;
            final parsedStart = int.tryParse(startAyahCtrl.text.trim());
            final parsedEnd = int.tryParse(endAyahCtrl.text.trim());
            final validRange = parsedStart != null &&
                parsedEnd != null &&
                parsedStart >= 1 &&
                parsedEnd >= parsedStart &&
                parsedEnd <= maxAyah;
            final rangeCount = validRange ? (parsedEnd - parsedStart + 1) : 0;

            return AlertDialog(
              backgroundColor: AppColors.surface,
              title: const Text('إضافة هدف ذكي'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'قوالب سريعة:',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ActionChip(
                          label: const Text('سورة الكهف كل جمعة'),
                          onPressed: () {
                            final kahf = state.repository.getSurah(18);
                            setDialogState(() {
                              titleCtrl.text = 'سورة الكهف كل جمعة';
                              category = SmartGoalCategory.read;
                              frequency = SmartGoalFrequency.friday;
                              scopeMode = 0;
                              targetSurahId = 18;
                              startAyahCtrl.text = '1';
                              endAyahCtrl.text = '${kahf?.ayahs.length ?? 110}';
                              errorMsg = null;
                            });
                          },
                        ),
                        ActionChip(
                          label: const Text('مراجعة الجزء 30'),
                          onPressed: () {
                            setDialogState(() {
                              titleCtrl.text = 'مراجعة الجزء 30';
                              category = SmartGoalCategory.review;
                              frequency = SmartGoalFrequency.weekly;
                              scopeMode = 1;
                              targetJuz = 30;
                              targetSurahId = 78;
                              errorMsg = null;
                            });
                          },
                        ),
                        ActionChip(
                          label: const Text('ورد 15 آية يومياً'),
                          onPressed: () {
                            setDialogState(() {
                              titleCtrl.text = 'ورد 15 آية يومياً';
                              category = SmartGoalCategory.memorize;
                              frequency = SmartGoalFrequency.daily;
                              scopeMode = 2;
                              ayahCountCtrl.text = '15';
                              errorMsg = null;
                            });
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'نوع الهدف',
                      style:
                          TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final c in SmartGoalCategory.values)
                          ChoiceChip(
                            label: Text(switch (c) {
                              SmartGoalCategory.memorize => 'حفظ',
                              SmartGoalCategory.review => 'مراجعة',
                              SmartGoalCategory.read => 'قراءة',
                            }),
                            selected: category == c,
                            selectedColor: AppColors.mint,
                            labelStyle: TextStyle(
                              color: category == c
                                  ? AppColors.background
                                  : AppColors.textPrimary,
                            ),
                            onSelected: (_) =>
                                setDialogState(() => category = c),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'المجال',
                      style:
                          TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          label: const Text('سورة (من — إلى)'),
                          selected: scopeMode == 0,
                          selectedColor: AppColors.mint,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            color: scopeMode == 0
                                ? AppColors.background
                                : AppColors.textPrimary,
                          ),
                          onSelected: (_) {
                            setDialogState(() {
                              scopeMode = 0;
                              errorMsg = null;
                              if (targetSurahId == null && surahs.isNotEmpty) {
                                targetSurahId = surahs.first.id;
                                startAyahCtrl.text = '1';
                                endAyahCtrl.text =
                                    '${surahs.first.ayahs.length}';
                              }
                            });
                          },
                        ),
                        ChoiceChip(
                          label: const Text('جزء كامل'),
                          selected: scopeMode == 1,
                          selectedColor: AppColors.mint,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            color: scopeMode == 1
                                ? AppColors.background
                                : AppColors.textPrimary,
                          ),
                          onSelected: (_) => setDialogState(() {
                            scopeMode = 1;
                            errorMsg = null;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('عدد آيات عام'),
                          selected: scopeMode == 2,
                          selectedColor: AppColors.mint,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            color: scopeMode == 2
                                ? AppColors.background
                                : AppColors.textPrimary,
                          ),
                          onSelected: (_) => setDialogState(() {
                            scopeMode = 2;
                            errorMsg = null;
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (scopeMode == 0 && surahs.isNotEmpty) ...[
                      DropdownButtonFormField<int>(
                        initialValue:
                            surahs.any((s) => s.id == targetSurahId)
                                ? targetSurahId
                                : surahs.first.id,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'السورة',
                          isDense: true,
                        ),
                        items: surahs
                            .map(
                              (s) => DropdownMenuItem<int>(
                                value: s.id,
                                child: Text(
                                  '${s.id}. ${s.name} (${s.ayahs.length} آية)',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val == null) return;
                          final s = state.repository.getSurah(val);
                          setDialogState(() {
                            targetSurahId = val;
                            startAyahCtrl.text = '1';
                            endAyahCtrl.text = '${s?.ayahs.length ?? 1}';
                            errorMsg = null;
                          });
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: startAyahCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'من آية',
                                isDense: true,
                              ),
                              onChanged: (_) =>
                                  setDialogState(() => errorMsg = null),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: endAyahCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'إلى آية',
                                isDense: true,
                              ),
                              onChanged: (_) =>
                                  setDialogState(() => errorMsg = null),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        validRange
                            ? 'عدد الآيات المستهدفة: $rangeCount آية (من 1 إلى $maxAyah)'
                            : 'أدخل مجالاً صحيحاً بين 1 و $maxAyah',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: validRange ? AppColors.mint : AppColors.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ] else if (scopeMode == 1) ...[
                      DropdownButtonFormField<int>(
                        initialValue: targetJuz,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'اختر الجزء',
                          isDense: true,
                        ),
                        items: List.generate(
                          30,
                          (idx) => DropdownMenuItem<int>(
                            value: idx + 1,
                            child: Text('الجزء ${idx + 1}'),
                          ),
                        ),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => targetJuz = val);
                          }
                        },
                      ),
                    ] else ...[
                      TextField(
                        controller: ayahCountCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'عدد الآيات المستهدفة',
                          hintText: '10',
                          isDense: true,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      decoration: InputDecoration(
                        labelText: 'عنوان الهدف (اختياري)',
                        hintText: scopeMode == 0 && selectedSurah != null
                            ? 'مثال: ${switch (category) {
                                SmartGoalCategory.memorize => 'حفظ',
                                SmartGoalCategory.review => 'مراجعة',
                                SmartGoalCategory.read => 'قراءة',
                              }} ${selectedSurah.name}'
                            : 'مثال: ورد المراجعة اليومي',
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'التكرار',
                      style:
                          TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final f in SmartGoalFrequency.values)
                          ChoiceChip(
                            label: Text(switch (f) {
                              SmartGoalFrequency.daily => 'يومياً',
                              SmartGoalFrequency.friday => 'كل جمعة',
                              SmartGoalFrequency.weekly => 'أسبوعياً',
                            }),
                            selected: frequency == f,
                            selectedColor: AppColors.gold,
                            labelStyle: TextStyle(
                              color: frequency == f
                                  ? AppColors.background
                                  : AppColors.textPrimary,
                            ),
                            onSelected: (_) =>
                                setDialogState(() => frequency = f),
                          ),
                      ],
                    ),
                    if (errorMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorMsg!,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () {
                    final catLabel = switch (category) {
                      SmartGoalCategory.memorize => 'حفظ',
                      SmartGoalCategory.review => 'مراجعة',
                      SmartGoalCategory.read => 'قراءة',
                    };

                    if (scopeMode == 0 && selectedSurah != null) {
                      if (!validRange) {
                        setDialogState(() {
                          errorMsg =
                              'يرجى إدخال مجال آيات صحيح بين 1 و $maxAyah.';
                        });
                        return;
                      }
                      final autoTitle = (parsedStart == 1 &&
                              parsedEnd == maxAyah)
                          ? '$catLabel ${selectedSurah.name}'
                          : '$catLabel ${selectedSurah.name} ($parsedStart - $parsedEnd)';
                      final finalTitle = titleCtrl.text.trim().isEmpty
                          ? autoTitle
                          : titleCtrl.text.trim();
                      state.addSmartGoal(
                        title: finalTitle,
                        category: category,
                        frequency: frequency,
                        targetSurahId: selectedSurah.id,
                        startAyah: parsedStart,
                        endAyah: parsedEnd,
                      );
                    } else if (scopeMode == 1) {
                      final finalTitle = titleCtrl.text.trim().isEmpty
                          ? '$catLabel الجزء $targetJuz'
                          : titleCtrl.text.trim();
                      state.addSmartGoal(
                        title: finalTitle,
                        category: category,
                        frequency: frequency,
                        targetJuz: targetJuz,
                      );
                    } else {
                      final customCount =
                          int.tryParse(ayahCountCtrl.text.trim()) ?? 10;
                      final finalTitle = titleCtrl.text.trim().isEmpty
                          ? 'ورد $customCount آية'
                          : titleCtrl.text.trim();
                      state.addSmartGoal(
                        title: finalTitle,
                        category: category,
                        frequency: frequency,
                        targetAyahCount: customCount > 0 ? customCount : 10,
                      );
                    }
                    Navigator.pop(ctx);
                  },
                  child: const Text('حفظ الهدف'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final completedCount = state.completedGoalsCount(now);
    final totalCount = state.smartGoals.length;
    final overallProgress = state.overallGoalsProgress(now);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'متابعة الأهداف',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    totalCount == 0
                        ? 'للحفظ والمراجعة والقراءة'
                        : 'أنجزت $completedCount من $totalCount أهداف (${(overallProgress * 100).round()}%)',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.mint,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              FilledButton.tonalIcon(
                onPressed: () => _showAddGoalDialog(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('هدف جديد'),
              ),
            ],
          ),
          if (totalCount > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: overallProgress,
                minHeight: 7,
                backgroundColor: AppColors.surfaceElevated,
                color: AppColors.mint,
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (state.smartGoals.isEmpty)
            Text(
              'لا توجد أهداف مخصصة بعد. أضف هدفاً مثل "سورة الكهف كل جمعة".',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            )
          else
            ...state.smartGoals.map((goal) {
              final done = goal.isCompletedForPeriod(now);
              final progress = goal.progressRatio(now);
              final currentAyahs = goal.currentProgressCount(now);
              final streak = goal.streakCount(now);
              final catColor = switch (goal.category) {
                SmartGoalCategory.memorize => AppColors.mint,
                SmartGoalCategory.review => AppColors.gold,
                SmartGoalCategory.read => AppColors.textSecondary,
              };

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: done
                        ? AppColors.mint.withValues(alpha: 0.45)
                        : AppColors.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Checkbox(
                          value: done,
                          activeColor: AppColors.mint,
                          onChanged: (_) =>
                              state.toggleSmartGoalCompletion(goal.id),
                        ),
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              final resume = goal.resumePosition(now);
                              final targetId = resume?.surahId ??
                                  goal.targetSurahId ??
                                  state.lastSurahId;
                              final initialAyah =
                                  resume?.ayahNumber ?? goal.startAyah ?? 1;
                              final surah = state.repository.getSurah(targetId);
                              if (surah != null) {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => ReaderScreen(
                                      surah: surah,
                                      initialAyahNumber: initialAyah,
                                    ),
                                  ),
                                );
                              }
                            },
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        goal.title,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14.5,
                                          decoration: done
                                              ? TextDecoration.lineThrough
                                              : TextDecoration.none,
                                          color: done
                                              ? AppColors.textMuted
                                              : AppColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    if (streak > 0)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.goldDim,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          '🔥 $streak',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.gold,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  () {
                                    final parts = <String>[
                                      goal.categoryLabel,
                                      goal.frequencyLabel,
                                      if (goal.rangeLabel != null)
                                        goal.rangeLabel!,
                                      '$currentAyahs/${goal.targetAyahCount} آية',
                                    ];
                                    final resume = goal.resumePosition(now);
                                    if (!done && resume != null) {
                                      parts.add(
                                        'توقفت عند ${resume.ayahNumber}',
                                      );
                                    }
                                    return parts.join(' • ');
                                  }(),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: catColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => state.deleteSmartGoal(goal.id),
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 19,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 5,
                                backgroundColor: AppColors.surface,
                                color: done ? AppColors.mint : catColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${(progress * 100).round()}%',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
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


class _WeeklyAccuracyCard extends StatelessWidget {
  final Map<String, WeeklyAccuracyStats> history;

  const _WeeklyAccuracyCard({required this.history});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final weeks = <MapEntry<String, WeeklyAccuracyStats?>>[];
    for (var i = 7; i >= 0; i--) {
      final dt = now.subtract(Duration(days: i * 7));
      final key = SmartGoal.periodKeyFor(SmartGoalFrequency.weekly, dt);
      final monday = dt.subtract(Duration(days: dt.weekday - 1));
      final label = '${monday.day}/${monday.month}';
      weeks.add(MapEntry(label, history[key]));
    }
    final hasAny = weeks.any((w) => w.value != null && w.value!.totalWords > 0);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.trending_up_rounded, color: AppColors.mint, size: 20),
              const SizedBox(width: 8),
              Text(
                'تطور الدقة الأسبوعي',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'نسبة الكلمات الصحيحة — آخر 8 أسابيع',
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 18),
          if (!hasAny)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'ابدأ أول جلسة تسميع ليظهر هنا منحنى تطور دقتك أسبوعياً.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
            )
          else
            SizedBox(
              height: 130,
              child: Column(
                children: [
                  Expanded(
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _WeeklyAccuracyPainter(
                        values: weeks
                            .map((w) => w.value?.accuracyPercent)
                            .toList(),
                        lineColor: AppColors.mint,
                        gridColor: AppColors.border,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: weeks.map((w) {
                      return Text(
                        w.key,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _WeeklyAccuracyPainter extends CustomPainter {
  final List<double?> values;
  final Color lineColor;
  final Color gridColor;

  _WeeklyAccuracyPainter({
    required this.values,
    required this.lineColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final ratio in [0.0, 0.5, 1.0]) {
      final y = size.height * (1 - ratio);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final points = <Offset>[];
    final count = values.length;
    for (var i = 0; i < count; i++) {
      final val = values[i];
      if (val == null) continue;
      final x = count <= 1 ? size.width / 2 : (i / (count - 1)) * size.width;
      final y = size.height * (1 - (val / 100.0).clamp(0.0, 1.0));
      points.add(Offset(x, y));
    }
    if (points.isEmpty) return;

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (points.length >= 2) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length; i++) {
        path.lineTo(points[i].dx, points[i].dy);
      }
      canvas.drawPath(path, linePaint);
    }

    final dotPaint = Paint()..color = lineColor;
    for (final p in points) {
      canvas.drawCircle(p, 4.2, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WeeklyAccuracyPainter oldDelegate) {
    return oldDelegate.values != values || oldDelegate.lineColor != lineColor;
  }
}

class _TopMistakesCard extends StatelessWidget {
  final AppState state;

  const _TopMistakesCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final items = state.topMistakeSurahs;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.analytics_outlined, color: AppColors.gold, size: 20),
              const SizedBox(width: 8),
              Text(
                'أكثر السور احتياجاً للمراجعة',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            Text(
              'لا توجد أخطاء مسجّلة حتى الآن — واصل تلاوتك!',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            )
          else
            for (final item in items) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${item.count} خطأ',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.error,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.surahName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          if (item.topAyahNumber != null)
                            Text(
                              'أكثر آية تكرر فيها الخطأ: الآية ${item.topAyahNumber}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        final surah = state.repository.getSurah(item.surahId);
                        if (surah != null) {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ReaderScreen(
                                surah: surah,
                                initialAyahNumber: item.topAyahNumber ?? 1,
                                initialMode: ReaderMode.reciteAi,
                              ),
                            ),
                          );
                        }
                      },
                      child: const Text('تدرّب'),
                    ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }
}
