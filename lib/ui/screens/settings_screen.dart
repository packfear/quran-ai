import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/core/utils/tajweed_colorizer.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:quran_ai/data/services/backup_service.dart';
import 'package:quran_ai/data/services/tafsir_service.dart';
import 'package:quran_ai/data/services/whisper_quran_service.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/widgets/voice_calibration_dialog.dart';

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
          Text(
            'المظهر والرؤية',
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
                RadioListTile<ThemeMode>(
                  contentPadding: EdgeInsets.zero,
                  value: ThemeMode.system,
                  groupValue: state.themeMode,
                  activeColor: AppColors.mint,
                  title: const Text('حسب النظام'),
                  subtitle: const Text(
                    'يتبدل تلقائياً بين النهار والليل حسب إعدادات الهاتف.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) {
                    if (v != null) state.setThemeMode(v);
                  },
                ),
                RadioListTile<ThemeMode>(
                  contentPadding: EdgeInsets.zero,
                  value: ThemeMode.light,
                  groupValue: state.themeMode,
                  activeColor: AppColors.mint,
                  title: const Text('الرؤية النهارية (ورقي مريح للعين)'),
                  subtitle: const Text(
                    'ألوان ورقية دافئة بدون توهج قاسٍ للقراءة نهاراً.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) {
                    if (v != null) state.setThemeMode(v);
                  },
                ),
                RadioListTile<ThemeMode>(
                  contentPadding: EdgeInsets.zero,
                  value: ThemeMode.dark,
                  groupValue: state.themeMode,
                  activeColor: AppColors.mint,
                  title: const Text('الرؤية الليلية (داكن هادئ)'),
                  subtitle: const Text(
                    'خلفية داكنة مريحة للعين في الإضاءة الخافتة.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) {
                    if (v != null) state.setThemeMode(v);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          Text(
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
          _TajweedSettingsCard(state: state),
          const SizedBox(height: 22),
          _RemindersSettingsCard(state: state),
          const SizedBox(height: 22),
          _BackupSettingsCard(state: state),
          const SizedBox(height: 22),

          Text(
            'التفاسير والبيان (بدون إنترنت)',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.mint,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'حمّل التفسير المفضّل لديك، ثم اضغط مطولاً على رقم أي آية في المصحف لعرض تفسيرها.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (state.tafsirError != null) ...[
                  Text(
                    state.tafsirError!,
                    style: TextStyle(fontSize: 12, color: AppColors.error),
                  ),
                  const SizedBox(height: 8),
                ],
                for (final edition in TafsirService.catalog) ...[
                  _SettingsTafsirRow(
                    edition: edition,
                    isDownloaded:
                        state.downloadedTafsirIds.contains(edition.id),
                    isSelected: state.selectedTafsirId == edition.id,
                    isDownloading: state.downloadingTafsirId == edition.id,
                    anyDownloading: state.downloadingTafsirId != null,
                    progress: state.tafsirDownloadProgress,
                    onSelect: () => state.setSelectedTafsir(edition.id),
                    onDownload: () => state.downloadTafsir(edition.id),
                    onDelete: () => state.deleteTafsir(edition.id),
                  ),
                  if (edition != TafsirService.catalog.last)
                    Divider(color: AppColors.border, height: 16),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Voice Calibration Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: state.voiceProfile.isCalibrated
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
                      Icons.graphic_eq_rounded,
                      color: state.voiceProfile.isCalibrated
                          ? AppColors.mint
                          : AppColors.gold,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'معايرة الصوت لـ «ترتيل خفيف»',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            state.voiceProfile.isCalibrated
                                ? 'تمت المعايرة • حساسية ${state.voiceProfile.adaptiveRmsThreshold.toStringAsFixed(4)} • توازن ${state.voiceProfile.gainFactor.toStringAsFixed(2)}x'
                                : 'اقرأ سورة الإخلاص لمرة واحدة لضبط الميكروفون ورفع دقة الاستنباط.',
                            style: TextStyle(
                              fontSize: 12,
                              color: state.voiceProfile.isCalibrated
                                  ? AppColors.mint
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () =>
                            showVoiceCalibrationDialog(context, state),
                        icon: const Icon(Icons.mic_rounded, size: 18),
                        label: Text(
                          state.voiceProfile.isCalibrated
                              ? 'إعادة المعايرة (سورة الإخلاص)'
                              : 'بدء معايرة الصوت',
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.mint,
                          foregroundColor: AppColors.background,
                        ),
                      ),
                    ),
                    if (state.voiceProfile.isCalibrated) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'إعادة للافتراضي',
                        onPressed: state.resetVoiceCalibration,
                        icon: Icon(
                          Icons.refresh_rounded,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          Text(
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
                  value: RecitationEngine.groqWhisper,
                  groupValue: state.recitationEngine,
                  activeColor: AppColors.mint,
                  title: const Text('Groq Whisper (أونلاين فائق السرعة)'),
                  subtitle: const Text(
                    'نموذج whisper-large-v3-turbo المجاني عبر الإنترنت بدقة وسرعة عالية جداً.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) {
                    if (v != null) state.setRecitationEngine(v);
                  },
                ),
                RadioListTile<RecitationEngine>(
                  contentPadding: EdgeInsets.zero,
                  value: RecitationEngine.tarteelWhisper,
                  groupValue: state.recitationEngine,
                  activeColor: AppColors.mint,
                  title: Text(state.tarteelModelVariant.title),
                  subtitle: const Text(
                    'نموذج قرآني متخصص يعمل على الجهاز دون إنترنت.',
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

          // Groq API Key Card
          _GroqApiKeyCard(
            initialKey: state.groqApiKey,
            onSave: (key) => state.setGroqApiKey(key),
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
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(
                          child: Text('ترتيل الخفيف (42 MB)'),
                        ),
                        selected: state.tarteelModelVariant ==
                            TarteelModelVariant.tiny,
                        selectedColor: AppColors.mint,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: state.tarteelModelVariant ==
                                  TarteelModelVariant.tiny
                              ? AppColors.background
                              : AppColors.textPrimary,
                        ),
                        onSelected: state.isDownloadingWhisper
                            ? null
                            : (_) => state.setTarteelModelVariant(
                                TarteelModelVariant.tiny),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(
                          child: Text('ترتيل الأساسي (81 MB)'),
                        ),
                        selected: state.tarteelModelVariant ==
                            TarteelModelVariant.base,
                        selectedColor: AppColors.mint,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: state.tarteelModelVariant ==
                                  TarteelModelVariant.base
                              ? AppColors.background
                              : AppColors.textPrimary,
                        ),
                        onSelected: state.isDownloadingWhisper
                            ? null
                            : (_) => state.setTarteelModelVariant(
                                TarteelModelVariant.base),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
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
                          Text(
                            '${state.tarteelModelVariant.title} (${state.tarteelModelVariant.sizeLabel})',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            state.whisperModelReady
                                ? 'مثبّت على الهاتف ويعمل 100% دون إنترنت'
                                : state.tarteelModelVariant ==
                                        TarteelModelVariant.tiny
                                    ? 'أسرع بـ 3× على الهاتف — حمّله مرة واحدة'
                                    : 'حمّله مرة واحدة لتشغيل محرك ترتيل',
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
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.mint,
                    ),
                  ),
                ],
                if (state.whisperError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    state.whisperError!,
                    style: TextStyle(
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
                      label: Text(
                        'تحميل النموذج الآن (${state.tarteelModelVariant.sizeLabel})',
                      ),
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

          Text(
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
                Divider(color: AppColors.border, height: 24),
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

          Text(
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
                                    'تحقق من توفر إصدار أحدث عبر Google Drive'),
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
                      style: TextStyle(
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
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.mint,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'يمكنك مغادرة هذه الصفحة ومتابعة استخدام التطبيق حتى يكتمل التحميل.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                if (state.updateError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    state.updateError!,
                    style: TextStyle(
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
                          ? SizedBox(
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

class _GroqApiKeyCard extends StatefulWidget {
  final String initialKey;
  final Future<void> Function(String key) onSave;

  const _GroqApiKeyCard({
    required this.initialKey,
    required this.onSave,
  });

  @override
  State<_GroqApiKeyCard> createState() => _GroqApiKeyCardState();
}

class _GroqApiKeyCardState extends State<_GroqApiKeyCard> {
  late final TextEditingController _controller;
  bool _obscure = true;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialKey);
  }

  @override
  void didUpdateWidget(covariant _GroqApiKeyCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialKey != widget.initialKey &&
        _controller.text != widget.initialKey) {
      _controller.text = widget.initialKey;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasKey = widget.initialKey.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: hasKey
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
                hasKey ? Icons.bolt_rounded : Icons.vpn_key_outlined,
                color: hasKey ? AppColors.mint : AppColors.gold,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'مفتاح Groq المجاني (whisper-large-v3-turbo)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      hasKey
                          ? 'مفعّل — يمكنك الحصول على مفتاح مجاني من console.groq.com'
                          : 'أنشئ مفتاحاً مجانياً بدون بطاقة من console.groq.com',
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
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            obscureText: _obscure,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              hintText: 'gsk_...',
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(
                  _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  size: 20,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () async {
                await widget.onSave(_controller.text);
                if (!mounted) return;
                setState(() => _saved = true);
                Future.delayed(const Duration(seconds: 2), () {
                  if (mounted) setState(() => _saved = false);
                });
              },
              icon: Icon(
                _saved ? Icons.check_rounded : Icons.save_outlined,
                size: 18,
                color: AppColors.mint,
              ),
              label: Text(_saved ? 'تم حفظ المفتاح' : 'حفظ مفتاح Groq'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsTafsirRow extends StatelessWidget {
  final TafsirEdition edition;
  final bool isDownloaded;
  final bool isSelected;
  final bool isDownloading;
  final bool anyDownloading;
  final double progress;
  final VoidCallback onSelect;
  final VoidCallback onDownload;
  final VoidCallback onDelete;

  const _SettingsTafsirRow({
    required this.edition,
    required this.isDownloaded,
    required this.isSelected,
    required this.isDownloading,
    required this.anyDownloading,
    required this.progress,
    required this.onSelect,
    required this.onDownload,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (isDownloaded)
              GestureDetector(
                onTap: onSelect,
                child: Icon(
                  isSelected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: isSelected ? AppColors.mint : AppColors.textMuted,
                  size: 22,
                ),
              )
            else
              Icon(
                Icons.menu_book_outlined,
                color: AppColors.textMuted,
                size: 20,
              ),
            const SizedBox(width: 10),
            Expanded(
              child: GestureDetector(
                onTap: isDownloaded ? onSelect : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${edition.nameAr} (${edition.approxSizeLabel})',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: isSelected && isDownloaded
                            ? AppColors.mint
                            : AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      '${edition.authorAr} • ${edition.descriptionAr}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (isDownloaded)
              IconButton(
                tooltip: 'حذف التفسير',
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.error,
                  size: 20,
                ),
              )
            else
              FilledButton(
                onPressed: anyDownloading ? null : onDownload,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.mint,
                  foregroundColor: AppColors.background,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('تحميل', style: TextStyle(fontSize: 12)),
              ),
          ],
        ),
        if (isDownloading) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: progress > 0 ? progress : null,
            backgroundColor: AppColors.surfaceElevated,
            color: AppColors.mint,
          ),
          const SizedBox(height: 4),
          Text(
            'جاري التحميل... ${(progress * 100).round()}%',
            style: TextStyle(fontSize: 11.5, color: AppColors.mint),
          ),
        ],
      ],
    );
  }
}

class _TajweedSettingsCard extends StatelessWidget {
  final AppState state;

  const _TajweedSettingsCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark;
    const rules = [
      TajweedRule.ghunnah,
      TajweedRule.idgham,
      TajweedRule.ikhfaIqlab,
      TajweedRule.qalqalah,
      TajweedRule.madd,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'أحكام التجويد الملوّنة',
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: state.tajweedEnabled,
                activeThumbColor: AppColors.mint,
                title: const Text(
                  'تفعيل تلوين أحكام التجويد',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'يميز الغنة والإدغام والإخفاء والقلقلة والمدود مع مراعاة رواية ${state.riwayah.label} (يتوقف تلقائياً أثناء التسميع الحي).',
                  style: const TextStyle(fontSize: 12),
                ),
                onChanged: (v) => state.setTajweedEnabled(v),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                children: rules.map((r) {
                  final color = r.color(isDark: isDark);
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        r.labelAr,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RemindersSettingsCard extends StatelessWidget {
  final AppState state;

  const _RemindersSettingsCard({required this.state});

  String _formatTime(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  Future<void> _pickTime(
    BuildContext context, {
    required int hour,
    required int minute,
    required ValueChanged<TimeOfDay> onPicked,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: hour, minute: minute),
    );
    if (picked != null) {
      onPicked(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = state.reminderSettings;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'التذكيرات والإشعارات الذكية',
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: r.dailyEnabled,
                activeThumbColor: AppColors.mint,
                title: const Text(
                  'تذكير الورد اليومي',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'الساعة ${_formatTime(r.dailyHour, r.dailyMinute)} • يُتخطّى تلقائياً إذا أتممت هدف اليوم.',
                  style: const TextStyle(fontSize: 12),
                ),
                onChanged: (v) => state.updateReminderSettings(
                  r.copyWith(dailyEnabled: v),
                ),
              ),
              if (r.dailyEnabled)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: () => _pickTime(
                      context,
                      hour: r.dailyHour,
                      minute: r.dailyMinute,
                      onPicked: (t) => state.updateReminderSettings(
                        r.copyWith(dailyHour: t.hour, dailyMinute: t.minute),
                      ),
                    ),
                    icon: const Icon(Icons.schedule_rounded, size: 17),
                    label: Text(
                      'تغيير الوقت (${_formatTime(r.dailyHour, r.dailyMinute)})',
                    ),
                  ),
                ),
              Divider(color: AppColors.border, height: 14),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: r.fridayKahfEnabled,
                activeThumbColor: AppColors.mint,
                title: const Text(
                  'تذكير سورة الكهف (كل جمعة)',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'يوم الجمعة الساعة ${_formatTime(r.fridayHour, r.fridayMinute)}',
                  style: const TextStyle(fontSize: 12),
                ),
                onChanged: (v) => state.updateReminderSettings(
                  r.copyWith(fridayKahfEnabled: v),
                ),
              ),
              if (r.fridayKahfEnabled)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: () => _pickTime(
                      context,
                      hour: r.fridayHour,
                      minute: r.fridayMinute,
                      onPicked: (t) => state.updateReminderSettings(
                        r.copyWith(fridayHour: t.hour, fridayMinute: t.minute),
                      ),
                    ),
                    icon: const Icon(Icons.schedule_rounded, size: 17),
                    label: Text(
                      'تغيير الوقت (${_formatTime(r.fridayHour, r.fridayMinute)})',
                    ),
                  ),
                ),
              Divider(color: AppColors.border, height: 14),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: r.weeklyReviewEnabled,
                activeThumbColor: AppColors.mint,
                title: const Text(
                  'تذكير المراجعة الأسبوعية',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'كل خميس الساعة ${_formatTime(r.weeklyHour, r.weeklyMinute)}',
                  style: const TextStyle(fontSize: 12),
                ),
                onChanged: (v) => state.updateReminderSettings(
                  r.copyWith(weeklyReviewEnabled: v),
                ),
              ),
              if (r.weeklyReviewEnabled)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: () => _pickTime(
                      context,
                      hour: r.weeklyHour,
                      minute: r.weeklyMinute,
                      onPicked: (t) => state.updateReminderSettings(
                        r.copyWith(weeklyHour: t.hour, weeklyMinute: t.minute),
                      ),
                    ),
                    icon: const Icon(Icons.schedule_rounded, size: 17),
                    label: Text(
                      'تغيير الوقت (${_formatTime(r.weeklyHour, r.weeklyMinute)})',
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: () async {
                  await state.sendTestNotification();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم إرسال إشعار تجريبي.'),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.notifications_active_outlined, size: 18),
                label: const Text('إرسال إشعار تجريبي'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BackupSettingsCard extends StatelessWidget {
  final AppState state;

  const _BackupSettingsCard({required this.state});

  Future<void> _export(BuildContext context) async {
    try {
      final jsonStr = state.exportBackupJson();
      await BackupService.shareBackupJson(jsonStr);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر تصدير النسخة الاحتياطية: $e')),
        );
      }
    }
  }

  Future<void> _import(BuildContext context) async {
    try {
      final rawJson = await BackupService.pickBackupJson();
      if (rawJson == null) return;
      final preview = BackupService.parseAndValidate(rawJson);
      if (!context.mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('تأكيد استيراد النسخة الاحتياطية'),
          content: Text(
            'سيتم استبدال بياناتك الحالية بمحتوى الملف:\n'
            '• العلامات والملاحظات: ${preview.bookmarksCount}\n'
            '• الأهداف الذكية: ${preview.smartGoalsCount}\n'
            '• أيام النشاط: ${preview.activeDaysCount}\n'
            '• الأخطاء المحفوظة: ${preview.mistakesCount}',
            style: const TextStyle(height: 1.6),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.mint,
                foregroundColor: AppColors.background,
              ),
              child: const Text('استيراد واستعادة'),
            ),
          ],
        ),
      );
      if (confirmed == true && context.mounted) {
        await state.importBackupJson(rawJson);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تمت استعادة النسخة الاحتياطية بنجاح.'),
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل الاستيراد: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'النسخ الاحتياطي والبيانات',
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
                'صدّر تقدمك والعلامات والملاحظات والأهداف كملف JSON آمن (بدون مفاتيح API) لاستعادتها على أي جهاز.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _export(context),
                      icon: const Icon(Icons.upload_file_rounded, size: 18),
                      label: const Text('تصدير JSON'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.mint,
                        foregroundColor: AppColors.background,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _import(context),
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('استيراد JSON'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
