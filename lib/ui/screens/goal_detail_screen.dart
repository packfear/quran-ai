import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/core/utils/goal_sessions_helper.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/screens/add_goal_screen.dart';
import 'package:quran_ai/ui/screens/goal_completions_screen.dart';
import 'package:quran_ai/ui/screens/goal_sessions_screen.dart';
import 'package:quran_ai/ui/screens/reader_screen.dart';

/// Goal details screen ("تفاصيل الهدف") matching the reference layout:
/// summary, start/end timeline, primary "مواصلة الجلسة" CTA, swipeable "التالي"
/// card with "إظهار الكل" -> GoalSessionsScreen, and "ختمات" history card.
class GoalDetailScreen extends StatelessWidget {
  final String goalId;

  const GoalDetailScreen({super.key, required this.goalId});

  void _openReaderForGoal(
    BuildContext context,
    AppState state,
    SmartGoal goal,
    GoalSessionItem? nextSession,
  ) {
    final now = DateTime.now();
    final resume = goal.resumePosition(now);
    final targetSurahId = resume?.surahId ??
        nextSession?.startSurahId ??
        goal.targetSurahId ??
        state.lastSurahId;
    final initialAyah = resume?.ayahNumber ??
        nextSession?.startAyahNumber ??
        goal.startAyah ??
        1;
    final surah = state.repository.getSurah(targetSurahId);
    if (surah == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(
          surah: surah,
          initialAyahNumber: initialAyah,
        ),
      ),
    );
  }

  void _openAllSessions(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GoalSessionsScreen(
          goalId: goalId,
          onlyUpcoming: true,
        ),
      ),
    );
  }

  void _openCompletions(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GoalCompletionsScreen(goalId: goalId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    SmartGoal? goal;
    for (final g in state.smartGoals) {
      if (g.id == goalId) {
        goal = g;
        break;
      }
    }

    if (goal == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('تفاصيل الهدف')),
        body: const Center(child: Text('لم يتم العثور على الهدف')),
      );
    }

    final activeGoal = goal;
    final now = DateTime.now();
    final sessions = GoalSessionsHelper.buildSessions(
      goal: activeGoal,
      repository: state.repository,
      now: now,
    );
    final nextSession = sessions.isNotEmpty
        ? sessions.firstWhere(
            (s) => s.isCurrent,
            orElse: () => sessions.first,
          )
        : null;

    final startDate = GoalSessionsHelper.alignStartDateForFrequency(
      activeGoal.startDate ?? activeGoal.createdAt,
      activeGoal.frequency,
    );
    final surah = activeGoal.targetSurahId != null
        ? state.repository.getSurah(activeGoal.targetSurahId!)
        : null;
    int? totalUnitsInRange;
    if (activeGoal.rangeMode == GoalRangeMode.surah && surah != null) {
      totalUnitsInRange = surah.ayahs.length;
    } else if (activeGoal.rangeMode == GoalRangeMode.ayahRange &&
        activeGoal.startAyah != null &&
        activeGoal.endAyah != null &&
        activeGoal.endAyah! >= activeGoal.startAyah!) {
      totalUnitsInRange = activeGoal.endAyah! - activeGoal.startAyah! + 1;
    } else if (activeGoal.rangeMode == GoalRangeMode.juz &&
        activeGoal.targetJuz != null) {
      var count = 0;
      for (final s in state.repository.surahs) {
        for (final a in s.ayahs) {
          if (a.juz == activeGoal.targetJuz) count++;
        }
      }
      totalUnitsInRange = count > 0 ? count : null;
    } else if (activeGoal.targetSurahId == 18 &&
        activeGoal.frequency == SmartGoalFrequency.friday) {
      // Legacy default Kahf goal saved before rangeMode was persisted as surah.
      totalUnitsInRange = surah?.ayahs.length ?? activeGoal.targetAyahCount;
    }
    final preview = GoalPlanPreview.calculate(
      rangeMode: activeGoal.rangeMode,
      portionUnit: activeGoal.portionUnit,
      portionAmount: activeGoal.portionAmount,
      frequency: activeGoal.frequency,
      intervalCount: activeGoal.intervalCount,
      startDate: startDate,
      totalUnitsInRange: totalUnitsInRange,
      startPage: activeGoal.startPage,
      endPage: activeGoal.endPage,
      startAyah: activeGoal.startAyah,
      endAyah: activeGoal.endAyah,
      reverseOrder: activeGoal.reverseOrder,
      rangeDisplayName: surah?.name,
      sessionPreviewLimit: 1,
    );
    final endDate = preview.estimatedEndDate;
    final allDone = sessions.isNotEmpty && sessions.every((s) => s.isCompleted);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // RTL Header: back button (start/right), centered title, edit (end/left)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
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
                  Expanded(
                    child: Text(
                      'تفاصيل الهدف',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'تعديل الهدف',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AddGoalScreen(initialGoal: activeGoal),
                        ),
                      );
                    },
                    icon: Icon(
                      Icons.edit_outlined,
                      color: AppColors.textPrimary,
                      size: 24,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                children: [
                  // Goal Title & Description
                  Text(
                    activeGoal.title,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    activeGoal.descriptionSummary(surahName: surah?.name),
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.textSecondary,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Start / End Dates Timeline
                  _DateRangeTimeline(
                    startLabel: GoalSessionsHelper.formatFullDateTime(
                      startDate,
                    ),
                    endLabel: GoalSessionsHelper.formatFullDateTime(
                      endDate,
                      hour: 23,
                      minute: 59,
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Primary CTA: مواصلة الجلسة
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: () => _openReaderForGoal(
                        context,
                        state,
                        activeGoal,
                        nextSession,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.mint,
                        foregroundColor: AppColors.background,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                      ),
                      child: const Text(
                        'مواصلة الجلسة',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Divider(color: AppColors.border, height: 1),
                  const SizedBox(height: 18),

                  // "التالي" Section
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'التالي',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      TextButton(
                        onPressed: () => _openAllSessions(context),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'إظهار الكل',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  if (allDone)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: AppColors.mint.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.mint,
                            size: 26,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'أتممت جميع جلسات هذا الهدف، بارك الله فيك!',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (nextSession != null) ...[
                    Dismissible(
                      key: ValueKey('session-${activeGoal.id}-${nextSession.index}'),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: AlignmentDirectional.centerEnd,
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        decoration: BoxDecoration(
                          color: AppColors.mint,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_outline_rounded,
                              color: AppColors.background,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'إكمال الجلسة',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppColors.background,
                              ),
                            ),
                          ],
                        ),
                      ),
                      onDismissed: (_) async {
                        final completedIndex = nextSession.index;
                        final remainingCount =
                            sessions.where((s) => !s.isCompleted).length;
                        final completesPeriod = remainingCount <= 1;
                        await state.markGoalSessionCompleted(
                          activeGoal.id,
                          completedIndex,
                          completesGoalForPeriod: completesPeriod,
                          now: now,
                        );
                        if (!context.mounted) return;
                        final messenger = ScaffoldMessenger.of(context);
                        messenger.hideCurrentSnackBar();
                        messenger.showSnackBar(
                          SnackBar(
                            duration: const Duration(seconds: 3),
                            behavior: SnackBarBehavior.floating,
                            persist: false,
                            content: Text(
                              completesPeriod
                                  ? 'أتممت هدف: ${activeGoal.title}!'
                                  : 'تم إكمال الجلسة: ${nextSession.title}',
                            ),
                            action: SnackBarAction(
                              label: 'تراجع',
                              onPressed: () {
                                state.unmarkGoalSessionCompleted(
                                  activeGoal.id,
                                  completedIndex,
                                  undoPeriodCompletion: completesPeriod,
                                  now: now,
                                );
                              },
                            ),
                          ),
                        );
                      },
                      child: _NextSessionCard(session: nextSession),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Text(
                        'اسحب إلى اليسار لإكماله يدوياً ←',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),

                  // "ختمات" Section
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'ختمات',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      TextButton(
                        onPressed: () => _openCompletions(context),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'إظهار الكل',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Text(
                          '1',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(width: 24),
                        Expanded(
                          child: Text(
                            GoalSessionsHelper.formatDateRange(
                              startDate,
                              endDate,
                            ),
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateRangeTimeline extends StatelessWidget {
  final String startLabel;
  final String endLabel;

  const _DateRangeTimeline({
    required this.startLabel,
    required this.endLabel,
  });

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 20,
            child: Column(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.textPrimary,
                      width: 2,
                    ),
                  ),
                  child: Center(
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 1.5,
                    color: AppColors.border,
                  ),
                ),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.textMuted,
                      width: 1.8,
                    ),
                  ),
                  child: Center(
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  startLabel,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  endLabel,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NextSessionCard extends StatelessWidget {
  final GoalSessionItem session;

  const _NextSessionCard({required this.session});

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        session.title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      GoalSessionsHelper.formatShortDate(session.date),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  session.pageRangeLabel,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (session.startAyahSnippet.isNotEmpty &&
                    session.endAyahSnippet.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 20,
                          child: Column(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.textPrimary,
                                    width: 2,
                                  ),
                                ),
                                child: Center(
                                  child: Container(
                                    width: 5,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  width: 1.5,
                                  color: AppColors.border,
                                ),
                              ),
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.textMuted,
                                    width: 1.8,
                                  ),
                                ),
                                child: Center(
                                  child: Container(
                                    width: 4,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      session.startAyahSnippet,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Amiri',
                                        fontSize: 16.5,
                                        color: AppColors.textPrimary,
                                        height: 1.5,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  _DetailAyahBadge(
                                    number: session.startAyahNumber,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      session.endAyahSnippet,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Amiri',
                                        fontSize: 16.5,
                                        color: AppColors.textPrimary,
                                        height: 1.5,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  _DetailAyahBadge(
                                    number: session.endAyahNumber,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                    'إلى: 11:59 م',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          LinearProgressIndicator(
            value: session.progress,
            minHeight: 5,
            backgroundColor: AppColors.surfaceElevated,
            color: AppColors.mint,
          ),
        ],
      ),
    );
  }
}

class _DetailAyahBadge extends StatelessWidget {
  final int number;

  const _DetailAyahBadge({required this.number});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.goldDim,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.6),
          width: 1.1,
        ),
      ),
      child: Text(
        GoalSessionsHelper.toArabicDigits(number),
        style: TextStyle(
          fontFamily: 'Amiri',
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: AppColors.gold,
          height: 1.1,
        ),
      ),
    );
  }
}
