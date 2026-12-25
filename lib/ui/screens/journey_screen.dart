import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/state/app_state.dart';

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
          const Text(
            'رحلتي',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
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
                      child: const Icon(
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
                          const Text(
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
                                style: const TextStyle(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.mint,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Text(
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
                            style: const TextStyle(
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
                            const AlwaysStoppedAnimation<Color>(AppColors.mint),
                        strokeCap: StrokeCap.round,
                      ),
                      Center(
                        child: Text(
                          '${state.todayMinutes}',
                          style: const TextStyle(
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
                      const Text(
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
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        remainingMinutes > 0
                            ? 'بقي $remainingMinutes دقيقة لإتمام وردك'
                            : 'أتممت هدفك اليومي، بارك الله فيك!',
                        style: const TextStyle(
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
                const Text(
                  'سجلّ النشاط',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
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
                    const Text(
                      'أقل',
                      style:
                          TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                    const SizedBox(width: 6),
                    for (final c in [
                      AppColors.surfaceElevated,
                      const Color(0xFF284839),
                      const Color(0xFF498468),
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
                    const Text(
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
                const Text(
                  'وقت التلاوة',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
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
                  value: '${state.accuracyPercent.round()}%',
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
                  ? const Icon(Icons.check_rounded,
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
                  color = const Color(0xFF3E6352);
                } else if (mins < 10) {
                  color = const Color(0xFF5FA383);
                } else {
                  color = AppColors.mint;
                }

                return Container(
                  width: cellSize,
                  height: cellSize,
                  margin: const EdgeInsets.only(bottom: 4),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(3.5),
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
                      ? const LinearGradient(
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
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
