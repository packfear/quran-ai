import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/state/app_state.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'الرواية والقراءة',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.mint,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RadioListTile<QuranRiwayah>(
                  contentPadding: EdgeInsets.zero,
                  value: QuranRiwayah.hafs,
                  groupValue: state.riwayah,
                  activeColor: AppColors.mint,
                  title: const Text('حفص عن عاصم'),
                  subtitle: const Text(
                    'الرسم العثماني وقراء رواية حفص.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) {
                    if (v != null) state.setRiwayah(v);
                  },
                ),
                RadioListTile<QuranRiwayah>(
                  contentPadding: EdgeInsets.zero,
                  value: QuranRiwayah.warsh,
                  groupValue: state.riwayah,
                  activeColor: AppColors.mint,
                  title: const Text('ورش عن نافع'),
                  subtitle: const Text(
                    'نص رواية ورش عن نافع وقراء ورش.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) {
                    if (v != null) state.setRiwayah(v);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          const Text(
            'اختيار محرك التسميع',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.mint,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RadioListTile<RecitationEngine>(
                  contentPadding: EdgeInsets.zero,
                  value: RecitationEngine.tarteelWhisper,
                  groupValue: state.recitationEngine,
                  activeColor: AppColors.mint,
                  title: const Text('محرك ترتيل (whisper-base-ar-quran)'),
                  subtitle: const Text(
                    'نموذج قرآني متخصص يعمل على الجهاز دون إنترنت بدقة عالية.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) {
                    if (v != null) state.setRecitationEngine(v);
                  },
                ),
                RadioListTile<RecitationEngine>(
                  contentPadding: EdgeInsets.zero,
                  value: RecitationEngine.localSpeech,
                  groupValue: state.recitationEngine,
                  activeColor: AppColors.mint,
                  title: const Text('المحرك المحلي (تعرّف أندرويد الصوتي)'),
                  subtitle: const Text(
                    'يعمل فوراً عبر التعرّف الصوتي المدمج في الجهاز + Levenshtein Distance.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) {
                    if (v != null) state.setRecitationEngine(v);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Tarteel Whisper Model Download Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: state.whisperModelReady
                    ? AppColors.mint.withValues(alpha: 0.45)
                    : AppColors.border,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      state.whisperModelReady
                          ? Icons.check_circle_rounded
                          : Icons.cloud_download_outlined,
                      color: state.whisperModelReady
                          ? AppColors.mint
                          : AppColors.gold,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'ملف محرك ترتيل (81 MB)',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            state.whisperModelReady
                                ? 'مثبّت على الهاتف ويعمل 100% دون إنترنت'
                                : 'حمّله مرة واحدة لتشغيل محرك ترتيل',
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
                if (state.isDownloadingWhisper) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: state.whisperDownloadProgress,
                    backgroundColor: AppColors.surfaceElevated,
                    color: AppColors.mint,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'جاري التحميل... ${(state.whisperDownloadProgress * 100).round()}%',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.mint,
                    ),
                  ),
                ],
                if (state.whisperError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    state.whisperError!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.error,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                if (state.whisperModelReady)
                  OutlinedButton.icon(
                    onPressed: state.deleteWhisperModel,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('حذف النموذج من الجهاز'),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: state.isDownloadingWhisper
                          ? null
                          : state.downloadWhisperModel,
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('تحميل محرك ترتيل الآن (81 MB)'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.mint,
                        foregroundColor: AppColors.background,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          const Text(
            'تفضيلات القراءة والورد اليومي',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.mint,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'هدف التلاوة اليومي: ${state.dailyGoalMinutes} دقيقة',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Slider(
                  value: state.dailyGoalMinutes.toDouble(),
                  min: 5,
                  max: 60,
                  divisions: 11,
                  activeColor: AppColors.mint,
                  onChanged: (v) =>
                      state.updateSettings(dailyGoal: v.round()),
                ),
                const SizedBox(height: 8),
                Text(
                  'حجم الخط القرآني: ${state.quranFontSize.round()}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Slider(
                  value: state.quranFontSize,
                  min: 18,
                  max: 36,
                  divisions: 9,
                  activeColor: AppColors.mint,
                  onChanged: (v) => state.updateSettings(fontSize: v),
                ),
                const Divider(color: AppColors.border, height: 24),
                const Text(
                  'نمط عرض المصحف',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                RadioListTile<MushafDisplayMode>(
                  contentPadding: EdgeInsets.zero,
                  value: MushafDisplayMode.cards,
                  groupValue: state.mushafDisplayMode,
                  activeColor: AppColors.mint,
                  title: const Text('بطاقات الآيات (العرض الافتراضي)'),
                  onChanged: (v) {
                    if (v != null) state.setMushafDisplayMode(v);
                  },
                ),
                RadioListTile<MushafDisplayMode>(
                  contentPadding: EdgeInsets.zero,
                  value: MushafDisplayMode.paperContinuous,
                  groupValue: state.mushafDisplayMode,
                  activeColor: AppColors.mint,
                  title: const Text('مصحف ورقي متصل (جميع السور متصلة)'),
                  onChanged: (v) {
                    if (v != null) state.setMushafDisplayMode(v);
                  },
                ),
                RadioListTile<MushafDisplayMode>(
                  contentPadding: EdgeInsets.zero,
                  value: MushafDisplayMode.paperPaged,
                  groupValue: state.mushafDisplayMode,
                  activeColor: AppColors.mint,
                  title: const Text('مصحف ورقي (كل صفحة على حدة 1–604)'),
                  onChanged: (v) {
                    if (v != null) state.setMushafDisplayMode(v);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          const Text(
            'تحديثات التطبيق',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.mint,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: state.availableUpdate != null
                    ? AppColors.mint.withValues(alpha: 0.45)
                    : AppColors.border,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      state.availableUpdate != null
                          ? Icons.system_update_rounded
                          : Icons.verified_outlined,
                      color: state.availableUpdate != null
                          ? AppColors.mint
                          : AppColors.gold,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'الإصدار الحالي: v${state.currentAppVersion}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            state.availableUpdate != null
                                ? 'تحديث جديد متاح: v${state.availableUpdate!.displayVersion}${state.availableUpdate!.formattedSize.isNotEmpty ? ' (${state.availableUpdate!.formattedSize})' : ''}'
                                : (state.updateStatusMessage ??
                                    'تحقق من توفر إصدار أحدث عبر GitHub Releases'),
                            style: TextStyle(
                              fontSize: 12,
                              color: state.availableUpdate != null
                                  ? AppColors.mint
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (state.availableUpdate != null &&
                    state.availableUpdate!.releaseNotes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      state.availableUpdate!.releaseNotes,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
                if (state.isDownloadingUpdate) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: state.updateDownloadProgress > 0
                        ? state.updateDownloadProgress
                        : null,
                    backgroundColor: AppColors.surfaceElevated,
                    color: AppColors.mint,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'جاري تحميل التحديث... ${(state.updateDownloadProgress * 100).round()}%',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.mint,
                    ),
                  ),
                ],
                if (state.updateError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    state.updateError!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.error,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                if (state.availableUpdate != null)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: state.isDownloadingUpdate
                          ? null
                          : state.downloadAndInstallUpdate,
                      icon: const Icon(Icons.download_for_offline_rounded,
                          size: 18),
                      label: const Text('تحميل وتثبيت التحديث'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.mint,
                        foregroundColor: AppColors.background,
                      ),
                    ),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: state.isCheckingUpdate
                          ? null
                          : () => state.checkForUpdates(silent: false),
                      icon: state.isCheckingUpdate
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.mint,
                              ),
                            )
                          : const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(state.isCheckingUpdate
                          ? 'جاري التحقق...'
                          : 'التحقق من التحديثات'),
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
