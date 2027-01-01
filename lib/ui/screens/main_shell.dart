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
                if (watched.hasPartialUpdateDownload &&
                    !watched.isDownloadingUpdate) ...[
                  const SizedBox(height: 10),
                  Builder(
                    builder: (_) {
                      final pct = (watched.updateDownloadProgress * 100).round();
                      final recMb = (watched.updateReceivedBytes / (1024 * 1024))
                          .toStringAsFixed(1);
                      final totMb = watched.updateTotalBytes > 0
                          ? ' / ${(watched.updateTotalBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
                          : ' MB';
                      return Text(
                        'يوجد تحميل غير مكتمل: $pct% ($recMb$totMb)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.gold,
                        ),
                      );
                    },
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
              if (watched.hasPartialUpdateDownload &&
                  !watched.isDownloadingUpdate)
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    state.restartUpdateDownload();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'تم حذف التحميل الجزئي وبدأ التحميل من جديد.',
                          ),
                        ),
                      );
                    }
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.error,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('حذف والبدء من جديد'),
                ),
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
                child: Text(
                  watched.hasPartialUpdateDownload
                      ? 'استكمال التحميل'
                      : 'تحديث الآن',
                ),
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
      body: Column(
        children: [
          Expanded(
            child: IndexedStack(
              index: _currentIndex,
              children: pages,
            ),
          ),
          _UpdateStatusBanner(state: state),
        ],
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

class _UpdateStatusBanner extends StatelessWidget {
  final AppState state;

  const _UpdateStatusBanner({required this.state});

  @override
  Widget build(BuildContext context) {
    final showDownloading = state.isDownloadingUpdate;
    final showError = state.updateError != null;
    final showReady = !showDownloading &&
        !showError &&
        state.downloadedUpdateApkPath != null;

    if (!showDownloading && !showError && !showReady) {
      return const SizedBox.shrink();
    }

    final percent = (state.updateDownloadProgress * 100).round();
    final Color accentColor =
        showError ? AppColors.error : AppColors.mint;
    final recMb = state.updateReceivedBytes > 0
        ? (state.updateReceivedBytes / (1024 * 1024)).toStringAsFixed(1)
        : null;
    final totMb = state.updateTotalBytes > 0
        ? (state.updateTotalBytes / (1024 * 1024)).toStringAsFixed(1)
        : null;
    final sizeDetail = recMb != null && totMb != null
        ? ' ($recMb / $totMb MB)'
        : '';

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accentColor.withValues(alpha: 0.45)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                showError
                    ? Icons.error_outline_rounded
                    : (showReady
                        ? Icons.install_mobile_rounded
                        : Icons.downloading_rounded),
                color: accentColor,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  showError
                      ? state.updateError!
                      : (showReady
                          ? 'اكتمل تحميل التحديث وجاهز للتثبيت'
                          : 'جاري تحميل التحديث... $percent%$sizeDetail'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (showDownloading)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'إيقاف مؤقت',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                  icon: Icon(
                    Icons.pause_rounded,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                  onPressed: () => state.pauseUpdateDownload(),
                ),
              if (showReady)
                TextButton(
                  onPressed: () => state.retryInstallDownloadedUpdate(),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: AppColors.mint,
                  ),
                  child: const Text('تثبيت الآن'),
                ),
              if (showError && state.hasPartialUpdateDownload)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'حذف والبدء من جديد',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: AppColors.error,
                  ),
                  onPressed: () => state.restartUpdateDownload(),
                ),
              if (showError)
                TextButton(
                  onPressed: () => state.retryInstallDownloadedUpdate(),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: AppColors.mint,
                  ),
                  child: Text(
                    state.hasPartialUpdateDownload
                        ? 'استكمال التحميل'
                        : 'إعادة المحاولة',
                  ),
                ),
              if (!showDownloading)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: AppColors.textMuted,
                  ),
                  onPressed: () => state.clearUpdateBanner(),
                ),
            ],
          ),
          if (showDownloading) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: state.updateDownloadProgress > 0
                  ? state.updateDownloadProgress
                  : null,
              backgroundColor: AppColors.surface,
              color: AppColors.mint,
              minHeight: 5,
            ),
          ],
        ],
      ),
    );
  }
}
