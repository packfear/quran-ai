import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/screens/home_screen.dart';
import 'package:quran_ai/ui/screens/journey_screen.dart';
import 'package:quran_ai/ui/screens/mushaf_screen.dart';
import 'package:quran_ai/ui/screens/review_screen.dart';
import 'package:quran_ai/ui/widgets/voice_calibration_dialog.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;
  String? _promptedUpdateTag;
  bool _promptedVoiceCalibration = false;

  void _setTab(int index) {
    setState(() => _currentIndex = index);
  }

  void _maybeShowUpdateDialog(AppState state) {
    final update = state.availableUpdate;
    if (update == null) return;
    if (update.tagName == state.dismissedUpdateTag) return;
    if (_promptedUpdateTag == update.tagName) return;

    _promptedUpdateTag = update.tagName;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (ctx) {
          final watched = context.watch<AppState>();
          return AlertDialog(
            backgroundColor: AppColors.surface,
            title: Row(
              children: [
                Icon(Icons.system_update_rounded, color: AppColors.mint),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('تحديث جديد متاح (v${update.displayVersion})'),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'الإصدار الحالي: v${watched.currentAppVersion}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (update.releaseNotes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 160),
                    child: SingleChildScrollView(
                      child: Text(
                        update.releaseNotes,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.mint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.mint.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    'يعمل التحديث في الخلفية داخل التطبيق، ويمكنك متابعة استخدام التطبيق بشكل طبيعي حتى يكتمل التحميل، وعند الاكتمال سيظهر لك طلب تثبيت التحديث تلقائياً.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (watched.isDownloadingUpdate) ...[
                  const SizedBox(height: 14),
                  LinearProgressIndicator(
                    value: watched.updateDownloadProgress > 0
                        ? watched.updateDownloadProgress
                        : null,
                    backgroundColor: AppColors.surfaceElevated,
                    color: AppColors.mint,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'جاري التحميل... ${(watched.updateDownloadProgress * 100).round()}%',
                    style: TextStyle(fontSize: 12, color: AppColors.mint),
                  ),
                ],
                if (watched.updateError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    watched.updateError!,
                    style: TextStyle(fontSize: 12, color: AppColors.error),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: watched.isDownloadingUpdate
                    ? null
                    : () {
                        state.dismissUpdate();
                        Navigator.pop(ctx);
                      },
                child: const Text('لاحقاً'),
              ),
              FilledButton(
                onPressed: watched.isDownloadingUpdate
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        state.downloadAndInstallUpdate();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'بدأ تحميل التحديث في الخلفية، يمكنك متابعة استخدام التطبيق.',
                              ),
                            ),
                          );
                        }
                      },
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.mint,
                  foregroundColor: AppColors.background,
                ),
                child: const Text('تحديث الآن'),
              ),
            ],
          );
        },
      );
    });
  }

  void _maybeShowVoiceCalibrationDialog(AppState state) {
    if (_promptedVoiceCalibration) return;
    if (!state.isInitialized || !state.whisperModelReady) return;
    if (state.voiceProfile.isCalibrated || state.voiceCalibrationPromptDismissed) {
      return;
    }
    if (state.availableUpdate != null &&
        state.availableUpdate!.tagName != state.dismissedUpdateTag) {
      return;
    }

    _promptedVoiceCalibration = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showVoiceCalibrationDialog(context, state);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    _maybeShowUpdateDialog(state);
    _maybeShowVoiceCalibrationDialog(state);

    final pages = [
      HomeScreen(onNavigateTab: _setTab),
      const MushafScreen(),
      const ReviewScreen(),
      const JourneyScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: SafeArea(
          top: false,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _NavItem(
                label: 'الرئيسية',
                icon: Icons.home_outlined,
                activeIcon: Icons.home_rounded,
                selected: _currentIndex == 0,
                onTap: () => _setTab(0),
              ),
              _NavItem(
                label: 'المصحف',
                icon: Icons.menu_book_outlined,
                activeIcon: Icons.menu_book_rounded,
                selected: _currentIndex == 1,
                onTap: () => _setTab(1),
              ),
              _NavItem(
                label: 'المراجعة',
                icon: Icons.fact_check_outlined,
                activeIcon: Icons.fact_check_rounded,
                selected: _currentIndex == 2,
                onTap: () => _setTab(2),
              ),
              _NavItem(
                label: 'رحلتي',
                icon: Icons.bar_chart_outlined,
                activeIcon: Icons.bar_chart_rounded,
                selected: _currentIndex == 3,
                onTap: () => _setTab(3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? AppColors.heroEmerald : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(
              selected ? activeIcon : icon,
              color: selected ? AppColors.mint : AppColors.textMuted,
              size: 22,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? AppColors.mint : AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
