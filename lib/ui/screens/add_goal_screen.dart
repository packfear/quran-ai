import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/core/utils/goal_sessions_helper.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/state/app_state.dart';

/// Full-page goal builder matching the "ورد جديد" flow:
/// حدد نيتك (أسم الورد، فعل، قسم، مدى، جدول) -> الإعدادات المتقدمة -> اقتراحات -> عاين الخطة -> أكّد.
class AddGoalScreen extends StatefulWidget {
  final SmartGoal? initialGoal;

  const AddGoalScreen({super.key, this.initialGoal});

  @override
  State<AddGoalScreen> createState() => _AddGoalScreenState();
}

class _AddGoalScreenState extends State<AddGoalScreen> {
  final TextEditingController _titleCtrl = TextEditingController();

  SmartGoalCategory _category = SmartGoalCategory.review;
  int _portionAmount = 2;
  GoalPortionUnit _portionUnit = GoalPortionUnit.page;

  GoalRangeMode _rangeMode = GoalRangeMode.quran;
  int? _targetSurahId;
  int _targetJuz = 30;
  int _startAyah = 1;
  int _endAyah = 7;
  int _startPage = 1;
  int _endPage = 604;

  SmartGoalFrequency _frequency = SmartGoalFrequency.daily;
  int _intervalCount = 1;

  DateTime _startDate = DateTime.now();
  bool _reverseOrder = false;
  TimeOfDay? _reminderTime;

  bool get _isEditing => widget.initialGoal != null;

  @override
  void initState() {
    super.initState();
    final g = widget.initialGoal;
    if (g != null) {
      _titleCtrl.text = g.title;
      _category = g.category;
      _portionAmount = g.portionAmount;
      _portionUnit = g.portionUnit;
      _rangeMode = g.rangeMode;
      _targetSurahId = g.targetSurahId;
      _targetJuz = g.targetJuz ?? 30;
      _startAyah = g.startAyah ?? 1;
      _endAyah = g.endAyah ?? 7;
      _startPage = g.startPage ?? 1;
      _endPage = g.endPage ?? 604;
      _frequency = g.frequency;
      _intervalCount = g.intervalCount;
      _startDate = g.startDate ?? g.createdAt;
      _reverseOrder = g.reverseOrder;
      if (g.reminderHour != null && g.reminderMinute != null) {
        _reminderTime = TimeOfDay(
          hour: g.reminderHour!,
          minute: g.reminderMinute!,
        );
      }
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  String _actionVerb(SmartGoalCategory c) => switch (c) {
        SmartGoalCategory.memorize => 'أحفظ',
        SmartGoalCategory.review => 'أراجع',
        SmartGoalCategory.read => 'أقرأ',
      };

  String _actionNoun(SmartGoalCategory c) => switch (c) {
        SmartGoalCategory.memorize => 'حفظ',
        SmartGoalCategory.review => 'مراجعة',
        SmartGoalCategory.read => 'قراءة',
      };

  String _freqUnitLabel(SmartGoalFrequency f) => switch (f) {
        SmartGoalFrequency.daily => 'يوم',
        SmartGoalFrequency.weekly => 'أسبوع',
        SmartGoalFrequency.friday => 'جمعة',
      };

  String _rangeChipLabel(AppState state) {
    switch (_rangeMode) {
      case GoalRangeMode.quran:
        return 'القرآن الكريم';
      case GoalRangeMode.juz:
        return 'الجزء $_targetJuz';
      case GoalRangeMode.surah:
        final s = _targetSurahId != null
            ? state.repository.getSurah(_targetSurahId!)
            : null;
        return s?.name ?? 'سورة';
      case GoalRangeMode.ayahRange:
        final s = _targetSurahId != null
            ? state.repository.getSurah(_targetSurahId!)
            : null;
        final name = s?.name ?? 'سورة';
        return '$name ($_startAyah – $_endAyah)';
      case GoalRangeMode.pageRange:
        return 'صفحة $_startPage – $_endPage';
    }
  }

  int? _exactTotalAyahsInRange(AppState state) {
    switch (_rangeMode) {
      case GoalRangeMode.surah:
        final s = _targetSurahId != null
            ? state.repository.getSurah(_targetSurahId!)
            : null;
        return s?.ayahs.length;
      case GoalRangeMode.ayahRange:
        if (_endAyah >= _startAyah) return _endAyah - _startAyah + 1;
        return null;
      case GoalRangeMode.juz:
        var count = 0;
        for (final s in state.repository.surahs) {
          for (final a in s.ayahs) {
            if (a.juz == _targetJuz) count++;
          }
        }
        return count > 0 ? count : null;
      case GoalRangeMode.quran:
      case GoalRangeMode.pageRange:
        return null;
    }
  }

  int _resolveTargetAyahCountForGoal(AppState state) {
    if (_portionUnit == GoalPortionUnit.ayah) {
      return _portionAmount.clamp(1, 6236);
    }
    if (_rangeMode == GoalRangeMode.ayahRange && _endAyah >= _startAyah) {
      return (_endAyah - _startAyah + 1).clamp(1, 6236);
    }
    final exact = _exactTotalAyahsInRange(state);
    if (exact != null && exact > 0) return exact;
    if (_rangeMode == GoalRangeMode.pageRange && _endPage >= _startPage) {
      return ((_endPage - _startPage + 1) * (6236 / 604)).round().clamp(1, 6236);
    }
    return (_portionAmount * (1 / GoalPortionUnit.ayah.approxPagesPerUnit))
        .round()
        .clamp(1, 6236);
  }

  GoalPlanPreview _buildPreview(AppState state) {
    final surah = _targetSurahId != null
        ? state.repository.getSurah(_targetSurahId!)
        : null;
    return GoalPlanPreview.calculate(
      rangeMode: _rangeMode,
      portionUnit: _portionUnit,
      portionAmount: _portionAmount,
      frequency: _frequency,
      intervalCount: _intervalCount,
      startDate: _startDate,
      totalUnitsInRange: _exactTotalAyahsInRange(state),
      startPage: _startPage,
      endPage: _endPage,
      startAyah: _startAyah,
      endAyah: _endAyah,
      reverseOrder: _reverseOrder,
      rangeDisplayName: surah?.name,
    );
  }

  void _showInfo(String title, String message) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(title),
        content: Text(message, style: const TextStyle(height: 1.6)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('حسناً'),
          ),
        ],
      ),
    );
  }

  void _pickCategory() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'اختر فعل الورد',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              for (final c in SmartGoalCategory.values)
                ListTile(
                  leading: Icon(
                    switch (c) {
                      SmartGoalCategory.memorize => Icons.psychology_outlined,
                      SmartGoalCategory.review => Icons.replay_rounded,
                      SmartGoalCategory.read => Icons.menu_book_rounded,
                    },
                    color: _category == c ? AppColors.mint : AppColors.textMuted,
                  ),
                  title: Text(
                    'أنوي أن ${_actionVerb(c)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  trailing: _category == c
                      ? Icon(Icons.check_rounded, color: AppColors.mint)
                      : null,
                  onTap: () {
                    setState(() => _category = c);
                    Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickNumber({
    required String title,
    required int current,
    required int min,
    required int max,
    required ValueChanged<int> onSelected,
  }) {
    final ctrl = TextEditingController(text: '$current');
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            20 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: '$min - $max',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [1, 2, 3, 5, 7, 10, 15, 20]
                    .where((n) => n >= min && n <= max)
                    .map(
                      (n) => ActionChip(
                        label: Text('$n'),
                        onPressed: () {
                          onSelected(n);
                          Navigator.pop(ctx);
                        },
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.mint,
                  foregroundColor: AppColors.background,
                ),
                onPressed: () {
                  final parsed = int.tryParse(ctrl.text.trim()) ?? current;
                  onSelected(parsed.clamp(min, max));
                  Navigator.pop(ctx);
                },
                child: const Text('تطبيق'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickPortionUnit() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'اختر وحدة القسم',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              for (final u in GoalPortionUnit.values)
                ListTile(
                  title: Text(
                    u.singularLabel,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  trailing: _portionUnit == u
                      ? Icon(Icons.check_rounded, color: AppColors.mint)
                      : null,
                  onTap: () {
                    setState(() => _portionUnit = u);
                    Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickFrequencyUnit() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'اختر وحدة الجدول',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              for (final f in SmartGoalFrequency.values)
                ListTile(
                  title: Text(
                    _freqUnitLabel(f),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  trailing: _frequency == f
                      ? Icon(Icons.check_rounded, color: AppColors.mint)
                      : null,
                  onTap: () {
                    setState(() => _frequency = f);
                    Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickRange(AppState state) {
    final surahs = state.repository.surahs;
    var tempMode = _rangeMode;
    var tempSurahId = _targetSurahId ??
        (surahs.isNotEmpty ? surahs.first.id : null);
    var tempJuz = _targetJuz;
    final fromAyahCtrl = TextEditingController(text: '$_startAyah');
    final toAyahCtrl = TextEditingController(text: '$_endAyah');
    final fromPageCtrl = TextEditingController(text: '$_startPage');
    final toPageCtrl = TextEditingController(text: '$_endPage');
    String? errorMsg;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final selectedSurah = tempSurahId != null
              ? state.repository.getSurah(tempSurahId!)
              : null;
          final maxAyah = selectedSurah?.ayahs.length ?? 1;

          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                20 + MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'اختر مدى الورد',
                      style:
                          TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final entry in [
                          (GoalRangeMode.quran, 'القرآن الكريم'),
                          (GoalRangeMode.surah, 'سورة كاملة'),
                          (GoalRangeMode.juz, 'جزء محدد'),
                          (GoalRangeMode.ayahRange, 'آيات (من — إلى)'),
                          (GoalRangeMode.pageRange, 'صفحات (من — إلى)'),
                        ])
                          ChoiceChip(
                            label: Text(entry.$2),
                            selected: tempMode == entry.$1,
                            selectedColor: AppColors.mint,
                            labelStyle: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: tempMode == entry.$1
                                  ? AppColors.background
                                  : AppColors.textPrimary,
                            ),
                            onSelected: (_) => setSheetState(() {
                              tempMode = entry.$1;
                              errorMsg = null;
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if ((tempMode == GoalRangeMode.surah ||
                            tempMode == GoalRangeMode.ayahRange) &&
                        surahs.isNotEmpty) ...[
                      DropdownButtonFormField<int>(
                        initialValue: surahs.any((s) => s.id == tempSurahId)
                            ? tempSurahId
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
                        onChanged: (v) {
                          if (v == null) return;
                          final s = state.repository.getSurah(v);
                          setSheetState(() {
                            tempSurahId = v;
                            fromAyahCtrl.text = '1';
                            toAyahCtrl.text = '${s?.ayahs.length ?? 1}';
                            errorMsg = null;
                          });
                        },
                      ),
                    ],
                    if (tempMode == GoalRangeMode.ayahRange) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: fromAyahCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'من آية',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: toAyahCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'إلى آية',
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'الحد الأقصى في هذه السورة: $maxAyah آية',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    if (tempMode == GoalRangeMode.juz) ...[
                      DropdownButtonFormField<int>(
                        initialValue: tempJuz,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'الجزء',
                          isDense: true,
                        ),
                        items: List.generate(
                          30,
                          (i) => DropdownMenuItem<int>(
                            value: i + 1,
                            child: Text('الجزء ${i + 1}'),
                          ),
                        ),
                        onChanged: (v) {
                          if (v != null) setSheetState(() => tempJuz = v);
                        },
                      ),
                    ],
                    if (tempMode == GoalRangeMode.pageRange) ...[
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: fromPageCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'من صفحة',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: toPageCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'إلى صفحة',
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'عدد صفحات المصحف: 1 إلى 604',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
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
                    const SizedBox(height: 16),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.mint,
                        foregroundColor: AppColors.background,
                      ),
                      onPressed: () {
                        if (tempMode == GoalRangeMode.ayahRange) {
                          final a = int.tryParse(fromAyahCtrl.text.trim());
                          final b = int.tryParse(toAyahCtrl.text.trim());
                          if (a == null ||
                              b == null ||
                              a < 1 ||
                              b < a ||
                              b > maxAyah) {
                            setSheetState(() => errorMsg =
                                'أدخل مجال آيات صحيح بين 1 و $maxAyah.');
                            return;
                          }
                          setState(() {
                            _rangeMode = tempMode;
                            _targetSurahId = tempSurahId;
                            _startAyah = a;
                            _endAyah = b;
                          });
                        } else if (tempMode == GoalRangeMode.pageRange) {
                          final p1 = int.tryParse(fromPageCtrl.text.trim());
                          final p2 = int.tryParse(toPageCtrl.text.trim());
                          if (p1 == null ||
                              p2 == null ||
                              p1 < 1 ||
                              p2 < p1 ||
                              p2 > 604) {
                            setSheetState(() => errorMsg =
                                'أدخل مجال صفحات صحيح بين 1 و 604.');
                            return;
                          }
                          setState(() {
                            _rangeMode = tempMode;
                            _startPage = p1;
                            _endPage = p2;
                          });
                        } else if (tempMode == GoalRangeMode.surah) {
                          setState(() {
                            _rangeMode = tempMode;
                            _targetSurahId = tempSurahId;
                          });
                        } else if (tempMode == GoalRangeMode.juz) {
                          setState(() {
                            _rangeMode = tempMode;
                            _targetJuz = tempJuz;
                          });
                        } else {
                          setState(() => _rangeMode = GoalRangeMode.quran);
                        }
                        Navigator.pop(ctx);
                      },
                      child: const Text('تأكيد المدى'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showPlanDetailsSheet(GoalPlanPreview preview) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.68,
          minChildSize: 0.4,
          maxChildSize: 0.92,
          builder: (ctx, scrollController) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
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
                Text(
                  'الخطة المخصصة (${preview.totalSessions} جلسة)',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${preview.portionSummary} • ${preview.durationLabel}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.separated(
                    controller: scrollController,
                    itemCount: preview.sessions.length,
                    separatorBuilder: (_, _) =>
                        Divider(color: AppColors.border, height: 1),
                    itemBuilder: (_, idx) {
                      final s = preview.sessions[idx];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 15,
                          backgroundColor:
                              AppColors.mint.withValues(alpha: 0.14),
                          child: Text(
                            '${s.index}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.mint,
                            ),
                          ),
                        ),
                        title: Text(
                          s.description,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        trailing: Text(
                          GoalPlanPreview.formatArabicDate(s.date),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmGoal(AppState state) async {
    final autoTitle =
        '${_actionNoun(_category)} ${_rangeChipLabel(state)}';
    final title =
        _titleCtrl.text.trim().isEmpty ? autoTitle : _titleCtrl.text.trim();

    final existing = widget.initialGoal;
    final goal = SmartGoal(
      id: existing?.id ?? 'goal-${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      category: _category,
      frequency: _frequency,
      targetSurahId: (_rangeMode == GoalRangeMode.surah ||
              _rangeMode == GoalRangeMode.ayahRange)
          ? _targetSurahId
          : (_rangeMode == GoalRangeMode.juz ? 78 : null),
      targetJuz: _rangeMode == GoalRangeMode.juz ? _targetJuz : null,
      startAyah: _rangeMode == GoalRangeMode.ayahRange ? _startAyah : null,
      endAyah: _rangeMode == GoalRangeMode.ayahRange ? _endAyah : null,
      startPage: _rangeMode == GoalRangeMode.pageRange ? _startPage : null,
      endPage: _rangeMode == GoalRangeMode.pageRange ? _endPage : null,
      portionAmount: _portionAmount,
      portionUnit: _portionUnit,
      rangeMode: _rangeMode,
      intervalCount: _intervalCount,
      startDate: _startDate,
      reverseOrder: _reverseOrder,
      reminderHour: _reminderTime?.hour,
      reminderMinute: _reminderTime?.minute,
      lastSurahId: existing?.lastSurahId,
      lastAyahNumber: existing?.lastAyahNumber,
      targetAyahCount: _resolveTargetAyahCountForGoal(state),
      completedAyahKeys: existing?.completedAyahKeys ?? const {},
      manuallyCompletedSessions:
          existing?.manuallyCompletedSessions ?? const {},
      progressPeriodKey: existing?.progressPeriodKey,
      completedPeriods: existing?.completedPeriods ?? const [],
      lastCompletedKey: existing?.lastCompletedKey,
      createdAt: existing?.createdAt ?? DateTime.now(),
    );

    if (_isEditing) {
      await state.updateSmartGoal(goal);
    } else {
      await state.saveSmartGoal(goal);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final preview = _buildPreview(state);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(_isEditing ? 'تعديل الورد' : 'ورد جديد'),
        centerTitle: false,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            Text(
              'حدد نيتك',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),

            // Main Intention Builder Card
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  // أسم الورد
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 82,
                          child: Text(
                            'أسم الورد',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _titleCtrl,
                            textAlign: TextAlign.center,
                            decoration: InputDecoration(
                              hintText: 'أسم الورد',
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: AppColors.border),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(color: AppColors.border, height: 1),

                  // فعل
                  _BuilderRow(
                    label: 'فعل',
                    onInfo: () => _showInfo(
                      'فعل الورد',
                      'اختر ما تنوي فعله في هذا الورد: الحفظ أو المراجعة أو القراءة.',
                    ),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          'أنوي أن',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        _MintPillChip(
                          label: _actionVerb(_category),
                          onTap: _pickCategory,
                        ),
                      ],
                    ),
                  ),
                  Divider(color: AppColors.border, height: 1),

                  // قسم
                  _BuilderRow(
                    label: 'قسم',
                    onInfo: () => _showInfo(
                      'قسم الورد',
                      'حدد مقدار الورد في كل جلسة (مثل: صفحتان، 10 آيات، ربع، حزب).',
                    ),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        _MintPillChip(
                          label: '$_portionAmount',
                          onTap: () => _pickNumber(
                            title: 'عدد ${_portionUnit.singularLabel}',
                            current: _portionAmount,
                            min: 1,
                            max: 100,
                            onSelected: (v) =>
                                setState(() => _portionAmount = v),
                          ),
                        ),
                        _MintPillChip(
                          label: _portionUnit.singularLabel,
                          onTap: _pickPortionUnit,
                        ),
                        Text(
                          'من',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(color: AppColors.border, height: 1),

                  // مدى
                  _BuilderRow(
                    label: 'مدى',
                    onInfo: () => _showInfo(
                      'مدى الورد',
                      'اختر النطاق الذي يشمله الورد: القرآن الكريم كاملاً، سورة محددة، جزء، أو مجال آيات/صفحات (من — إلى).',
                    ),
                    child: _MintPillChip(
                      label: _rangeChipLabel(state),
                      onTap: () => _pickRange(state),
                    ),
                  ),
                  Divider(color: AppColors.border, height: 1),

                  // جدول
                  _BuilderRow(
                    label: 'جدول',
                    onInfo: () => _showInfo(
                      'جدول الورد',
                      'حدد كل كم يوم أو أسبوع أو جمعة تتكرر جلسة هذا الورد.',
                    ),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          'كل',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        _MintPillChip(
                          label: '$_intervalCount',
                          onTap: () => _pickNumber(
                            title: 'عدد الفترات',
                            current: _intervalCount,
                            min: 1,
                            max: 30,
                            onSelected: (v) =>
                                setState(() => _intervalCount = v),
                          ),
                        ),
                        _MintPillChip(
                          label: _freqUnitLabel(_frequency),
                          onTap: _pickFrequencyUnit,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // الإعدادات المتقدمة
            Material(
              color: AppColors.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: AppColors.border),
              ),
              child: Theme(
                data: Theme.of(context).copyWith(
                  dividerColor: Colors.transparent,
                ),
                child: ExpansionTile(
                  title: const Text(
                    'الإعدادات المتقدمة',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('تاريخ البدء'),
                      trailing: Text(
                        GoalPlanPreview.formatArabicDate(_startDate),
                        style: TextStyle(
                          color: AppColors.mint,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _startDate,
                          firstDate: DateTime.now()
                              .subtract(const Duration(days: 30)),
                          lastDate: DateTime.now()
                              .add(const Duration(days: 365 * 2)),
                        );
                        if (picked != null) {
                          setState(() => _startDate = picked);
                        }
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _reverseOrder,
                      activeThumbColor: AppColors.mint,
                      title: const Text('الترتيب العكسي (من الناس للفاتحة)'),
                      onChanged: (v) => setState(() => _reverseOrder = v),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('وقت تذكير مخصص (اختياري)'),
                      trailing: Text(
                        _reminderTime != null
                            ? '${_reminderTime!.hour.toString().padLeft(2, '0')}:${_reminderTime!.minute.toString().padLeft(2, '0')}'
                            : 'غير محدد',
                        style: TextStyle(
                          color: AppColors.mint,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _reminderTime ??
                              const TimeOfDay(hour: 20, minute: 0),
                        );
                        if (picked != null) {
                          setState(() => _reminderTime = picked);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            // اقتراحات
            Material(
              color: AppColors.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: AppColors.border),
              ),
              child: Theme(
                data: Theme.of(context).copyWith(
                  dividerColor: Colors.transparent,
                ),
                child: ExpansionTile(
                  title: const Text(
                    'اقتراحات',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ActionChip(
                          label: const Text('ختمة القرآن (صفحتان يومياً)'),
                          onPressed: () => setState(() {
                            _titleCtrl.text = 'ختمة القرآن الكريم';
                            _category = SmartGoalCategory.read;
                            _portionAmount = 2;
                            _portionUnit = GoalPortionUnit.page;
                            _rangeMode = GoalRangeMode.quran;
                            _frequency = SmartGoalFrequency.daily;
                            _intervalCount = 1;
                          }),
                        ),
                        ActionChip(
                          label: const Text('سورة الكهف كل جمعة'),
                          onPressed: () => setState(() {
                            final kahf = state.repository.getSurah(18);
                            _titleCtrl.text = 'سورة الكهف كل جمعة';
                            _category = SmartGoalCategory.read;
                            _portionAmount = 1;
                            _portionUnit = GoalPortionUnit.surah;
                            _rangeMode = GoalRangeMode.surah;
                            _targetSurahId = 18;
                            _startAyah = 1;
                            _endAyah = kahf?.ayahs.length ?? 110;
                            _frequency = SmartGoalFrequency.friday;
                            _intervalCount = 1;
                            _startDate =
                                GoalSessionsHelper.alignStartDateForFrequency(
                              _startDate,
                              SmartGoalFrequency.friday,
                            );
                          }),
                        ),
                        ActionChip(
                          label: const Text('مراجعة الجزء 30'),
                          onPressed: () => setState(() {
                            _titleCtrl.text = 'مراجعة الجزء 30';
                            _category = SmartGoalCategory.review;
                            _portionAmount = 1;
                            _portionUnit = GoalPortionUnit.page;
                            _rangeMode = GoalRangeMode.juz;
                            _targetJuz = 30;
                            _frequency = SmartGoalFrequency.daily;
                            _intervalCount = 1;
                          }),
                        ),
                        ActionChip(
                          label: const Text('حفظ 15 آية يومياً'),
                          onPressed: () => setState(() {
                            _titleCtrl.text = 'ورد 15 آية يومياً';
                            _category = SmartGoalCategory.memorize;
                            _portionAmount = 15;
                            _portionUnit = GoalPortionUnit.ayah;
                            _rangeMode = GoalRangeMode.quran;
                            _frequency = SmartGoalFrequency.daily;
                            _intervalCount = 1;
                          }),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),

            // عاين الخطة
            Text(
              'عاين الخطة',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Text(
                    '${preview.totalSessions} جلسة',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    preview.portionSummary,
                    style: TextStyle(
                      fontSize: 15,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    preview.durationLabel,
                    style: TextStyle(
                      fontSize: 14.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => _showPlanDetailsSheet(preview),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.mint,
                      foregroundColor: AppColors.background,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: const Text(
                      'اعرض الخطة المخصصة',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // أكّد
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton(
                onPressed: () => _confirmGoal(state),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.mint,
                  foregroundColor: AppColors.background,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 34,
                    vertical: 13,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                child: const Text(
                  'أكّد',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BuilderRow extends StatelessWidget {
  final String label;
  final VoidCallback onInfo;
  final Widget child;

  const _BuilderRow({
    required this.label,
    required this.onInfo,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          SizedBox(
            width: 82,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                InkWell(
                  onTap: onInfo,
                  borderRadius: BorderRadius.circular(12),
                  child: Icon(
                    Icons.info_rounded,
                    size: 16,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.center,
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _MintPillChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _MintPillChip({
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.mint.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: AppColors.mint.withValues(alpha: 0.65),
              width: 1.3,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: AppColors.isDark ? AppColors.mint : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
