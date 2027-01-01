import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/core/utils/goal_sessions_helper.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/state/app_state.dart';

/// Displays completed sessions for a goal and the history of all completed
/// goals ("ختمات"). Opened via "إظهار الكل" in the "ختمات" section or Home.
class GoalCompletionsScreen extends StatelessWidget {
  final String? goalId;

  const GoalCompletionsScreen({super.key, this.goalId});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final now = DateTime.now();

    SmartGoal? focusGoal;
    if (goalId != null) {
      for (final g in state.smartGoals) {
        if (g.id == goalId) {
          focusGoal = g;
          break;
        }
      }
    }

    final completedSessions = focusGoal != null
        ? GoalSessionsHelper.buildSessions(
            goal: focusGoal,
            repository: state.repository,
            now: now,
          ).where((s) => s.isCompleted).toList()
        : const <GoalSessionItem>[];

    final completedGoals = state.completedGoalsForHistory;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Row(
                children: [
                  Material(
                    color: AppColors.surface,
                    shape: CircleBorder(
                      side: BorderSide(
                        color: AppColors.textPrimary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.of(context).pop(),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          Icons.chevron_right_rounded,
                          size: 22,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'ختمات',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: (completedSessions.isEmpty && completedGoals.isEmpty)
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.workspace_premium_outlined,
                              size: 56,
                              color: AppColors.textMuted,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'لا توجد ختمات مكتملة بعد',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'عند إكمال أي جلسة أو هدف سيظهر هنا مع تاريخ الإنجاز.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                      children: [
                        if (focusGoal != null && completedSessions.isNotEmpty) ...[
                          Text(
                            'جلسات مكتملة — ${focusGoal.title}',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          for (final s in completedSessions)
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppColors.mint.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.check_circle_rounded,
                                    color: AppColors.mint,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          s.title,
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${s.pageRangeLabel} • ${GoalSessionsHelper.formatShortDate(s.date)}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (focusGoal.manuallyCompletedSessions
                                      .contains(s.index))
                                    TextButton(
                                      onPressed: () {
                                        state.unmarkGoalSessionCompleted(
                                          focusGoal!.id,
                                          s.index,
                                          undoPeriodCompletion:
                                              focusGoal.isCompletedForPeriod(now),
                                          now: now,
                                        );
                                      },
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        foregroundColor: AppColors.textSecondary,
                                      ),
                                      child: const Text('تراجع'),
                                    ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 18),
                        ],
                        if (completedGoals.isNotEmpty) ...[
                          Text(
                            'الأهداف المكتملة',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          for (final g in completedGoals)
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppColors.gold.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.workspace_premium_rounded,
                                    color: AppColors.gold,
                                    size: 24,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          g.title,
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          () {
                                            final count =
                                                g.completedPeriods.isNotEmpty
                                                    ? g.completedPeriods.length
                                                    : (g.isCompletedForPeriod(now)
                                                        ? 1
                                                        : g.manuallyCompletedSessions
                                                            .length);
                                            final status =
                                                g.isCompletedForPeriod(now)
                                                    ? 'مكتمل لهذه الدورة'
                                                    : 'دورات منجزة';
                                            return '$status • $count • ${g.frequencyLabel}';
                                          }(),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (g.isCompletedForPeriod(now))
                                    TextButton(
                                      onPressed: () {
                                        if (g.manuallyCompletedSessions
                                            .isNotEmpty) {
                                          state.unmarkGoalSessionCompleted(
                                            g.id,
                                            g.manuallyCompletedSessions.first,
                                            undoPeriodCompletion: true,
                                            now: now,
                                          );
                                        } else {
                                          state.toggleSmartGoalCompletion(g.id);
                                        }
                                      },
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        foregroundColor: AppColors.mint,
                                      ),
                                      child: const Text('إعادة تفعيل'),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
