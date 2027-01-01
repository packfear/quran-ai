import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/core/utils/goal_sessions_helper.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/screens/goal_completions_screen.dart';
import 'package:quran_ai/ui/screens/reader_screen.dart';

/// Full vertical timeline of sessions for a SmartGoal ("جلسات").
class GoalSessionsScreen extends StatefulWidget {
  final String goalId;
  final bool onlyUpcoming;

  const GoalSessionsScreen({
    super.key,
    required this.goalId,
    this.onlyUpcoming = true,
  });

  @override
  State<GoalSessionsScreen> createState() => _GoalSessionsScreenState();
}

class _GoalSessionsScreenState extends State<GoalSessionsScreen> {
  int? _expandedSessionIndex;

  void _openSessionReader(
    BuildContext context,
    AppState state,
    SmartGoal goal,
    GoalSessionItem session,
  ) {
    final now = DateTime.now();
    final resume = session.isCurrent ? goal.resumePosition(now) : null;
    final targetSurahId = resume?.surahId ?? session.startSurahId;
    final initialAyah = resume?.ayahNumber ?? session.startAyahNumber;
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    SmartGoal? goal;
    for (final g in state.smartGoals) {
      if (g.id == widget.goalId) {
        goal = g;
        break;
      }
    }

    if (goal == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('جلسات')),
        body: const Center(child: Text('لم يتم العثور على الهدف')),
      );
    }

    final activeGoal = goal;
    final now = DateTime.now();
    final allSessions = GoalSessionsHelper.buildSessions(
      goal: activeGoal,
      repository: state.repository,
      now: now,
    );
    final sessions = widget.onlyUpcoming
        ? allSessions.where((s) => !s.isCompleted).toList()
        : allSessions;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // RTL Header: circular back button on start (right), "جلسات" on end (left)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Row(
                children: [
                  _CircularBackButton(
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  Text(
                    widget.onlyUpcoming ? 'التالي' : 'جلسات',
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
              child: sessions.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              size: 54,
                              color: AppColors.mint,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'أتممت جميع الجلسات الحالية!',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () {
                                Navigator.of(context).pushReplacement(
                                  MaterialPageRoute(
                                    builder: (_) => GoalCompletionsScreen(
                                      goalId: activeGoal.id,
                                    ),
                                  ),
                                );
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.mint,
                                foregroundColor: AppColors.background,
                              ),
                              child: const Text('عرض الختمات'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                itemCount: sessions.length,
                itemBuilder: (context, idx) {
                  final session = sessions[idx];
                  final isFirst = idx == 0;
                  final isLast = idx == sessions.length - 1;
                  final isExpanded = session.isCurrent ||
                      _expandedSessionIndex == session.index;

                  final lineColor = session.isCompleted || session.isCurrent
                      ? AppColors.gold.withValues(alpha: 0.75)
                      : AppColors.border;

                  final iconData = session.isCompleted
                      ? Icons.event_available_rounded
                      : (session.isCurrent
                          ? Icons.event_note_rounded
                          : Icons.event_outlined);

                  final iconColor = session.isCompleted || session.isCurrent
                      ? AppColors.gold
                      : AppColors.textMuted;

                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Vertical timeline column (start / right side in RTL)
                        SizedBox(
                          width: 34,
                          child: Column(
                            children: [
                              Expanded(
                                child: Container(
                                  width: 2,
                                  color: isFirst
                                      ? Colors.transparent
                                      : (sessions[idx - 1].isCompleted
                                          ? AppColors.gold
                                              .withValues(alpha: 0.75)
                                          : AppColors.border),
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                child: Icon(
                                  iconData,
                                  size: 22,
                                  color: iconColor,
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  width: 2,
                                  color: isLast
                                      ? Colors.transparent
                                      : lineColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Session Card
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _TimelineSessionCard(
                              session: session,
                              isExpanded: isExpanded,
                              onTap: () {
                                if (session.isCurrent) return;
                                setState(() {
                                  _expandedSessionIndex =
                                      _expandedSessionIndex == session.index
                                          ? null
                                          : session.index;
                                });
                              },
                              onContinue: () => _openSessionReader(
                                context,
                                state,
                                activeGoal,
                                session,
                              ),
                            ),
                          ),
                        ),
                      ],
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

class _TimelineSessionCard extends StatelessWidget {
  final GoalSessionItem session;
  final bool isExpanded;
  final VoidCallback onTap;
  final VoidCallback onContinue;

  const _TimelineSessionCard({
    required this.session,
    required this.isExpanded,
    required this.onTap,
    required this.onContinue,
  });

  @override
  Widget build(BuildContext context) {
    final shortDate = GoalSessionsHelper.formatShortDate(session.date);

    return Material(
      color: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: session.isCurrent
              ? AppColors.mint.withValues(alpha: 0.35)
              : AppColors.border,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          session.title,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            shortDate,
                            style: TextStyle(
                              fontSize: 12,
                              color: session.isCompleted
                                  ? AppColors.textMuted
                                  : AppColors.textSecondary,
                              decoration: session.isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          if (session.isCompleted)
                            Text(
                              'مكتملة',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.mint,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    session.pageRangeLabel,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (isExpanded &&
                      session.startAyahSnippet.isNotEmpty &&
                      session.endAyahSnippet.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _AyahPreviewTimeline(
                      startText: session.startAyahSnippet,
                      startNumber: session.startAyahNumber,
                      endText: session.endAyahSnippet,
                      endNumber: session.endAyahNumber,
                    ),
                  ],
                  if (isExpanded) ...[
                    const SizedBox(height: 12),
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
                ],
              ),
            ),
            if (isExpanded) ...[
              LinearProgressIndicator(
                value: session.progress,
                minHeight: 4,
                backgroundColor: AppColors.surfaceElevated,
                color: AppColors.mint,
              ),
              Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Text(
                      '${session.index} جلسة',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: onContinue,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.mint,
                        borderRadius: const BorderRadiusDirectional.only(
                          topStart: Radius.circular(14),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            session.isCompleted
                                ? 'إعادة القراءة'
                                : 'مواصلة الجلسة',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.background,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_left_rounded,
                            size: 18,
                            color: AppColors.background,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (session.isCompleted)
              Container(
                height: 5,
                color: AppColors.mint,
              ),
          ],
        ),
      ),
    );
  }
}

class _AyahPreviewTimeline extends StatelessWidget {
  final String startText;
  final int startNumber;
  final String endText;
  final int endNumber;

  const _AyahPreviewTimeline({
    required this.startText,
    required this.startNumber,
    required this.endText,
    required this.endNumber,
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
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        startText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 16,
                          color: AppColors.textPrimary,
                          height: 1.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _AyahBadge(number: startNumber),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        endText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 16,
                          color: AppColors.textPrimary,
                          height: 1.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _AyahBadge(number: endNumber),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AyahBadge extends StatelessWidget {
  final int number;

  const _AyahBadge({required this.number});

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

class _CircularBackButton extends StatelessWidget {
  final VoidCallback onTap;

  const _CircularBackButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: CircleBorder(
        side: BorderSide(color: AppColors.textPrimary.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(
            Icons.chevron_right_rounded,
            size: 22,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
