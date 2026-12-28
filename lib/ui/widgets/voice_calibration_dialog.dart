import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/data/services/voice_calibration_service.dart';
import 'package:quran_ai/data/services/whisper_quran_service.dart';
import 'package:quran_ai/state/app_state.dart';

Future<void> showVoiceCalibrationDialog(
  BuildContext context,
  AppState state,
) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _VoiceCalibrationDialog(appState: state),
  );
}

enum _CalibrationStep { intro, measuringNoise, readingIkhlas, analyzing, done }

class _VoiceCalibrationDialog extends StatefulWidget {
  final AppState appState;

  const _VoiceCalibrationDialog({required this.appState});

  @override
  State<_VoiceCalibrationDialog> createState() =>
      _VoiceCalibrationDialogState();
}

class _VoiceCalibrationDialogState extends State<_VoiceCalibrationDialog> {
  final AudioRecorder _recorder = AudioRecorder();
  StreamSubscription<Uint8List>? _audioSub;

  _CalibrationStep _step = _CalibrationStep.intro;
  final List<double> _noiseRmsSamples = [];
  final List<double> _speechRmsSamples = [];
  final BytesBuilder _speechPcmBuffer = BytesBuilder(copy: false);
  double _liveLevel = 0.0;
  String? _error;
  VoiceProfile? _resultProfile;
  String _recognizedPreview = '';

  @override
  void dispose() {
    _audioSub?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _startCalibration() async {
    setState(() {
      _error = null;
      _noiseRmsSamples.clear();
      _speechRmsSamples.clear();
      _speechPcmBuffer.clear();
      _step = _CalibrationStep.measuringNoise;
    });

    try {
      final hasPermission = await _recorder.hasPermission();
      if (!hasPermission) {
        if (!mounted) return;
        setState(() {
          _error = 'يرجى السماح بصلاحية الميكروفون لإجراء معايرة الصوت.';
          _step = _CalibrationStep.intro;
        });
        return;
      }

      final stream = await _recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
        ),
      );

      _audioSub?.cancel();
      _audioSub = stream.listen((chunk) {
        if (!mounted) return;
        final rms = WhisperQuranService.computePcm16Rms(chunk);
        if (_step == _CalibrationStep.measuringNoise) {
          _noiseRmsSamples.add(rms);
        } else if (_step == _CalibrationStep.readingIkhlas) {
          _speechRmsSamples.add(rms);
          _speechPcmBuffer.add(chunk);
        }
        setState(() => _liveLevel = (rms * 8).clamp(0.0, 1.0));
      });

      // Step 1: 1.5s ambient noise measurement
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (!mounted) return;
      setState(() => _step = _CalibrationStep.readingIkhlas);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذّر بدء التسجيل: $e';
        _step = _CalibrationStep.intro;
      });
    }
  }

  Future<void> _finishReading() async {
    if (_step != _CalibrationStep.readingIkhlas) return;
    setState(() => _step = _CalibrationStep.analyzing);

    try {
      await _audioSub?.cancel();
      _audioSub = null;
      await _recorder.stop();

      final pcmBytes = _speechPcmBuffer.takeBytes();
      var learnedSubs = <String, String>{};
      var accuracy = 1.0;

      // First compute raw calibration so we can apply gain before Whisper check
      final preProfile = VoiceCalibrationService.computeCalibrationFromSamples(
        noiseRmsSamples: _noiseRmsSamples,
        speechRmsSamples: _speechRmsSamples,
      );

      if (widget.appState.whisperModelReady && pcmBytes.length > 6400) {
        try {
          final tempDir = await getTemporaryDirectory();
          final wavFile = File('${tempDir.path}/voice_calibration_ikhlas.wav');
          final normalizedPcm = VoiceCalibrationService.applyGainPcm16(
            pcmBytes,
            preProfile.gainFactor,
          );
          await wavFile.writeAsBytes(
            WhisperQuranService.buildWavBytes(normalizedPcm),
            flush: true,
          );
          final text = await widget.appState.whisperService.transcribeWav(
            wavFile.path,
            variant: widget.appState.tarteelModelVariant,
            initialPrompt: VoiceCalibrationService.ikhlasReferenceText,
          );
          _recognizedPreview = text.trim();
          final analysis = VoiceCalibrationService.analyzeCalibrationTranscript(
            _recognizedPreview,
          );
          learnedSubs = analysis.substitutions;
          accuracy = analysis.accuracy;
          if (await wavFile.exists()) {
            await wavFile.delete();
          }
        } catch (_) {
          // Audio level calibration still succeeds even if Whisper preview fails
        }
      }

      final finalProfile = VoiceCalibrationService.computeCalibrationFromSamples(
        noiseRmsSamples: _noiseRmsSamples,
        speechRmsSamples: _speechRmsSamples,
        learnedSubstitutions: learnedSubs,
        accuracyScore: accuracy,
      );
      await widget.appState.saveVoiceProfile(finalProfile);

      if (!mounted) return;
      setState(() {
        _resultProfile = finalProfile;
        _step = _CalibrationStep.done;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'حدث خطأ أثناء تحليل الصوت: $e';
        _step = _CalibrationStep.intro;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Row(
        children: [
          Icon(Icons.graphic_eq_rounded, color: AppColors.mint),
          const SizedBox(width: 8),
          const Expanded(
            child: Text('معايرة الصوت لـ «ترتيل خفيف»'),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              Text(
                _error!,
                style: TextStyle(color: AppColors.error, fontSize: 12.5),
              ),
              const SizedBox(height: 10),
            ],
            if (_step == _CalibrationStep.intro) ...[
              const Text(
                'لتحسين دقة استنباط الآيات من صوتك وميكروفون هاتفك لمرة واحدة، سنقوم بقياس هدوء الغرفة ثم تقرأ سورة الإخلاص.',
                style: TextStyle(fontSize: 13.5, height: 1.5),
              ),
            ] else if (_step == _CalibrationStep.measuringNoise) ...[
              const Text(
                'الخطوة 1/2: التزم الصمت لمدة ثانيتين لقياس ضوضاء الخلفية...',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              LinearProgressIndicator(
                backgroundColor: AppColors.surfaceElevated,
                color: AppColors.gold,
              ),
            ] else if (_step == _CalibrationStep.readingIkhlas) ...[
              Text(
                'الخطوة 2/2: اقرأ سورة الإخلاص بصوتك المعتاد:',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.mint,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ\nقُلْ هُوَ اللَّهُ أَحَدٌ ﴿١﴾ اللَّهُ الصَّمَدُ ﴿٢﴾ لَمْ يَلِدْ وَلَمْ يُولَدْ ﴿٣﴾ وَلَمْ يَكُن لَّهُ كُفُوًا أَحَدٌ ﴿٤﴾',
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: AppTheme.quranTextStyle(fontSize: 21),
                ),
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: _liveLevel,
                backgroundColor: AppColors.surfaceElevated,
                color: AppColors.mint,
              ),
            ] else if (_step == _CalibrationStep.analyzing) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('جاري تحليل بصمة الصوت وضبط الحساسية...'),
                  ],
                ),
              ),
            ] else if (_step == _CalibrationStep.done && _resultProfile != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.mint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.mint.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'تمت معايرة صوتك بنجاح!',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.mint,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '• حساسية الالتقاط: ${_resultProfile!.adaptiveRmsThreshold.toStringAsFixed(4)}\n'
                      '• معامل موازنة الصوت: ${_resultProfile!.gainFactor.toStringAsFixed(2)}x\n'
                      '• أنماط نطق متكيّفة: ${_resultProfile!.learnedSubstitutions.length}',
                      style: const TextStyle(fontSize: 12.5, height: 1.5),
                    ),
                    if (_recognizedPreview.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'ما سمعه ترتيل: $_recognizedPreview',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (_step == _CalibrationStep.intro) ...[
          TextButton(
            onPressed: () {
              widget.appState.dismissVoiceCalibrationPrompt();
              Navigator.pop(context);
            },
            child: const Text('تخطي'),
          ),
          FilledButton.icon(
            onPressed: _startCalibration,
            icon: const Icon(Icons.mic_rounded, size: 18),
            label: const Text('بدء المعايرة'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.mint,
              foregroundColor: AppColors.background,
            ),
          ),
        ] else if (_step == _CalibrationStep.readingIkhlas) ...[
          FilledButton.icon(
            onPressed: _finishReading,
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('أتممت القراءة'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.mint,
              foregroundColor: AppColors.background,
            ),
          ),
        ] else if (_step == _CalibrationStep.done) ...[
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.mint,
              foregroundColor: AppColors.background,
            ),
            child: const Text('تم'),
          ),
        ],
      ],
    );
  }
}
