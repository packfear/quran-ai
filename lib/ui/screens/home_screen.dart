import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/core/utils/goal_sessions_helper.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/screens/goal_completions_screen.dart';
import 'package:quran_ai/ui/screens/goal_detail_screen.dart';
import 'package:quran_ai/ui/screens/mutashabihat_screen.dart';
import 'package:quran_ai/ui/screens/reader_screen.dart';
import 'package:quran_ai/ui/screens/settings_screen.dart';
import 'package:quran_ai/ui/widgets/contour_card.dart';
import 'package:quran_ai/ui/widgets/reciters_sheet.dart';

class HomeScreen extends StatelessWidget {
  final void Function(int tabIndex) onNavigateTab;

  const HomeScreen({super.key, required this.onNavigateTab});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final lastSurah = state.lastSurah;
    final surahName = lastSurah?.name ?? 'سورة البقرة';

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        children: [
          // Top Header
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.heroEmerald,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.menu_book_rounded,
                  color: AppColors.textPrimary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Quran AI',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      'رفيقك الذكي في التلاوة',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => onNavigateTab(1),
                icon: const Icon(Icons.search_rounded, size: 24),
                tooltip: 'بحث في المصحف',
              ),
              IconButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                },
                icon: const Icon(Icons.settings_outlined, size: 24),
                tooltip: 'الإعدادات',
              ),
            ],
          ),
          const SizedBox(height: 22),

          // Date & Hero Greeting
          Text(
            _arabicDateLabel(),
            style: TextStyle(
              fontSize: 13,
              color: AppColors.gold,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          RichText(
            text: TextSpan(
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w800,
                height: 1.25,
                fontFamily: 'Cairo',
              ),
              children: [
                TextSpan(
                  text: 'اقرأ، ',
                  style: TextStyle(color: AppColors.textPrimary),
                ),
                TextSpan(
                  text: 'ونحن نُصغي.',
                  style: TextStyle(color: AppColors.mint),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'رفيق ذكي يتابع تلاوتك كلمةً كلمة، ويُنبّهك إلى أخطائك.',
            style: TextStyle(
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: AppColors.mint,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'الذكاء الاصطناعي جاهز • يعمل دون إنترنت',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),

          // Daily Wird Hero Card
          ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: CustomPaint(
              painter: ContourBackgroundPainter(),
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: AppColors.heroEmerald.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: AppColors.mint.withValues(alpha: 0.18),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.background.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppColors.mint.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.circle, size: 7, color: AppColors.mint),
                              SizedBox(width: 6),
                              Text(
                                'وِردك اليوم',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.menu_book_outlined,
                          color: AppColors.textPrimary,
                          size: 24,
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'تابع من حيث توقفت',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      surahName,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'من الآية ${state.lastAyahNumber} • الصفحة ${state.lastPage} • ${state.riwayah.label}',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: () {
                          if (lastSurah != null) {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ReaderScreen(
                                  surah: lastSurah,
                                  initialAyahNumber: state.lastAyahNumber,
                                  initialMode: ReaderMode.reciteAi,
                                ),
                              ),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.ctaLight,
                          foregroundColor: AppColors.background,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          elevation: 0,
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'واصل التلاوة',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Icon(Icons.arrow_forward_rounded, size: 22),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          if (state.smartGoals.isNotEmpty) ...[
            _HomeGoalTrackingCard(
              state: state,
              onOpenGoalsTab: () => onNavigateTab(3),
            ),
            const SizedBox(height: 20),
          ] else
            const SizedBox(height: 6),

          // Progress Section
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'تقدّمك',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                'كل خطوة تُحسب',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _HomeStatCard(
                  icon: Icons.local_fire_department_rounded,
                  iconColor: AppColors.gold,
                  iconBg: AppColors.goldDim,
                  value: '${state.currentStreak}',
                  unit: 'يوم',
                  label: 'سلسلة الاستمرار',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _HomeStatCard(
                  icon: Icons.menu_book_rounded,
                  iconColor: AppColors.mint,
                  iconBg: AppColors.mintDim,
                  value: '${state.weeklyAyahsCount}',
                  unit: 'آيات',
                  label: 'تتبّعها معك هذا الأسبوع',
                ),
              ),
            ],
          ),
          const SizedBox(height: 26),

          // How would you like to start?
          Text(
            'كيف تحب أن تبدأ؟',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          ActionModeTile(
            title: 'سمّع وصحّح بالذكاء الاصطناعي',
            subtitle: 'يتابعك كلمةً كلمة ويُنبّهك عند الخطأ',
            icon: Icons.mic_none_rounded,
            iconColor: AppColors.mint,
            iconBgColor: AppColors.mintDim,
            onTap: () {
              if (lastSurah != null) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ReaderScreen(
                      surah: lastSurah,
                      initialAyahNumber: state.lastAyahNumber,
                      initialMode: ReaderMode.reciteAi,
                    ),
                  ),
                );
              }
            },
          ),
          const SizedBox(height: 10),
          ActionModeTile(
            title: 'اختبر حفظك',
            subtitle: 'الآيات مخفية وتظهر كلما تلوتها',
            icon: Icons.visibility_off_outlined,
            iconColor: AppColors.textSecondary,
            iconBgColor: AppColors.surfaceElevated,
            onTap: () {
              if (lastSurah != null) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ReaderScreen(
                      surah: lastSurah,
                      initialAyahNumber: state.lastAyahNumber,
                      initialMode: ReaderMode.hideMemorize,
                    ),
                  ),
                );
              }
            },
          ),
          const SizedBox(height: 10),
          ActionModeTile(
            title: 'استمع إلى القرّاء',
            subtitle:
                '${state.availableReciters.length} قرّاء • اضغط مطولاً للاختيار',
            icon: Icons.headphones_outlined,
            iconColor: AppColors.gold,
            iconBgColor: AppColors.goldDim,
            onLongPress: () => showRecitersBottomSheet(context, state),
            onTap: () {
              if (lastSurah != null) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ReaderScreen(
                      surah: lastSurah,
                      initialAyahNumber: state.lastAyahNumber,
                      initialMode: ReaderMode.listen,
                    ),
                  ),
                );
              }
            },
          ),
          const SizedBox(height: 10),
          ActionModeTile(
            title: 'راجع أخطاءك',
            subtitle: 'تدرّب على المواضع التي أخطأت فيها',
            icon: Icons.fact_check_outlined,
            iconColor: AppColors.error,
            iconBgColor: AppColors.errorDim,
            onTap: () => onNavigateTab(2),
          ),
          const SizedBox(height: 10),
          ActionModeTile(
            title: 'الآيات المتشابهة',
            subtitle: 'ابحث وقارن لتثبيت الحفظ',
            icon: Icons.layers_outlined,
            iconColor: AppColors.textSecondary,
            iconBgColor: AppColors.surfaceElevated,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const MutashabihatScreen()),
              );
            },
          ),
        ],
      ),
    );
  }

  String _arabicDateLabel() {
    final now = DateTime.now();
    const days = [
      'الإثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    const months = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    final dayName = days[(now.weekday - 1).clamp(0, 6)];
    final monthName = months[(now.month - 1).clamp(0, 11)];
    return '$dayName، ${now.day} $monthName';
  }
}

class _HomeStatCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String value;
  final String unit;
  final String label;

  const _HomeStatCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.value,
    required this.unit,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                unit,
                style: TextStyle(
                  fontSize: 15,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeGoalTrackingCard extends StatelessWidget {
  final AppState state;
  final VoidCallback onOpenGoalsTab;

  const _HomeGoalTrackingCard({
    required this.state,
    required this.onOpenGoalsTab,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final completed = state.completedGoalsCount(now);
    final total = state.smartGoals.length;
    final activeGoals =
        state.smartGoals.where((g) => !g.isCompletedForPeriod(now)).toList();

    final sessionByGoalId = <String, GoalSessionItem?>{};
    var progressSum = 0.0;
    for (final g in state.smartGoals) {
      if (g.isCompletedForPeriod(now)) {
        progressSum += 1.0;
      } else {
        final sessions = GoalSessionsHelper.buildSessions(
          goal: g,
          repository: state.repository,
          now: now,
        );
        final current = sessions.isNotEmpty
            ? sessions.firstWhere(
                (s) => s.isCurrent,
                orElse: () => sessions.first,
              )
            : null;
        sessionByGoalId[g.id] = current;
        progressSum += current?.progress ?? g.progressRatio(now);
      }
    }
    final progress = total > 0 ? (progressSum / total).clamp(0.0, 1.0) : 0.0;
    final overallPercent = (progress * 100).round();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.track_changes_rounded,
                    color: AppColors.mint,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'متابعة الأهداف',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              TextButton(
                onPressed: onOpenGoalsTab,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  '$completed/$total مكتمل • $overallPercent%',
                  style: TextStyle(
                    color: AppColors.mint,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: AppColors.surfaceElevated,
              color: AppColors.mint,
            ),
          ),
          if (activeGoals.isEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.check_circle_rounded, color: AppColors.mint, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'أتممت جميع أهدافك الحالية، أحسنت!',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const GoalCompletionsScreen(),
                      ),
                    );
                  },
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'عرض الختمات',
                    style: TextStyle(
                      color: AppColors.mint,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ] else
            for (final goal in activeGoals) ...[
              const SizedBox(height: 10),
              _HomeGoalRow(
                goal: goal,
                currentSession: sessionByGoalId[goal.id],
                now: now,
              ),
            ],
        ],
      ),
    );
  }
}

class _HomeGoalRow extends StatelessWidget {
  final SmartGoal goal;
  final GoalSessionItem? currentSession;
  final DateTime now;

  const _HomeGoalRow({
    required this.goal,
    required this.currentSession,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final done = goal.isCompletedForPeriod(now);
    final session = currentSession;
    final goalProgress =
        session != null ? session.progress : goal.progressRatio(now);
    final currentAyahs =
        session != null ? session.completedCount : goal.currentProgressCount(now);
    final totalAyahs =
        session != null ? session.totalCount : goal.targetAyahCount;
    final percent = (goalProgress * 100).round();

    return Material(
      color: AppColors.surfaceElevated,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: done
              ? AppColors.mint.withValues(alpha: 0.4)
              : AppColors.border,
        ),
      ),
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => GoalDetailScreen(goalId: goal.id),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      done
                          ? goal.title
                          : '${goal.title} ($currentAyahs/$totalAyahs آية • $percent%)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: done
                            ? AppColors.textMuted
                            : AppColors.textPrimary,
                        decoration: done
                            ? TextDecoration.lineThrough
                            : TextDecoration.none,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (done)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 15,
                          color: AppColors.mint,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'مكتمل',
                          style: TextStyle(
                            color: AppColors.mint,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        'تابع',
                        style: TextStyle(
                          color: AppColors.gold,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: goalProgress,
                  minHeight: 4,
                  backgroundColor: AppColors.surface,
                  color: AppColors.mint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
