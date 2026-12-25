import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/data/services/hybrid_ai_service.dart';
import 'package:quran_ai/state/app_state.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _tokenController;

  @override
  void initState() {
    super.initState();
    _tokenController = TextEditingController(
      text: context.read<AppState>().huggingFaceToken,
    );
  }

  @override
  void dispose() {
    _tokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'الذكاء الاصطناعي للتسميع (Hybrid Tarteel AI)',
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
                RadioListTile<AiEngineMode>(
                  contentPadding: EdgeInsets.zero,
                  value: AiEngineMode.hybridTarteel,
                  groupValue: state.aiEngineMode,
                  activeColor: AppColors.mint,
                  title: const Text('هجين: Tarteel AI + المحرك المحلي'),
                  subtitle: const Text(
                    'يستخدم نموذج tarteel-ai/whisper-base-ar-quran مجاناً عند الاتصال بالإنترنت، ويعود للمحرك المحلي تلقائياً دون إنترنت.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) {
                    if (v != null) state.updateSettings(engineMode: v);
                  },
                ),
                RadioListTile<AiEngineMode>(
                  contentPadding: EdgeInsets.zero,
                  value: AiEngineMode.localOffline,
                  groupValue: state.aiEngineMode,
                  activeColor: AppColors.mint,
                  title: const Text('المحرك المحلي فقط (دون إنترنت)'),
                  subtitle: const Text(
                    'تعرّف صوتي محلي + مطابقة قرآنية فورية بالكامل على الجهاز.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) {
                    if (v != null) state.updateSettings(engineMode: v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _tokenController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Hugging Face Token (اختياري ومجاني)',
                    hintText: 'hf_...',
                  ),
                  onChanged: (val) => state.updateSettings(hfToken: val),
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
                  title: const Text('مصحف ورقي متصل (مع فواصل الصفحات)'),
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
        ],
      ),
    );
  }
}
