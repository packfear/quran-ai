import 'dart:math' as math;
import 'dart:typed_data';
import 'package:quran_ai/core/utils/arabic_normalizer.dart';

class VoiceProfile {
  final bool isCalibrated;
  final double noiseFloorRms;
  final double speechMeanRms;
  final double adaptiveRmsThreshold;
  final double gainFactor;
  final Map<String, String> learnedSubstitutions;
  final double accuracyScore;

  const VoiceProfile({
    required this.isCalibrated,
    required this.noiseFloorRms,
    required this.speechMeanRms,
    required this.adaptiveRmsThreshold,
    required this.gainFactor,
    required this.learnedSubstitutions,
    required this.accuracyScore,
  });

  const VoiceProfile.defaults()
      : isCalibrated = false,
        noiseFloorRms = 0.003,
        speechMeanRms = 0.06,
        adaptiveRmsThreshold = 0.008,
        gainFactor = 1.0,
        learnedSubstitutions = const {},
        accuracyScore = 0.0;

  Map<String, dynamic> toJson() => {
        'isCalibrated': isCalibrated,
        'noiseFloorRms': noiseFloorRms,
        'speechMeanRms': speechMeanRms,
        'adaptiveRmsThreshold': adaptiveRmsThreshold,
        'gainFactor': gainFactor,
        'learnedSubstitutions': learnedSubstitutions,
        'accuracyScore': accuracyScore,
      };

  factory VoiceProfile.fromJson(Map<String, dynamic> json) {
    final rawSubs = json['learnedSubstitutions'] as Map<String, dynamic>? ?? const {};
    return VoiceProfile(
      isCalibrated: json['isCalibrated'] as bool? ?? false,
      noiseFloorRms: (json['noiseFloorRms'] as num?)?.toDouble() ?? 0.003,
      speechMeanRms: (json['speechMeanRms'] as num?)?.toDouble() ?? 0.06,
      adaptiveRmsThreshold:
          (json['adaptiveRmsThreshold'] as num?)?.toDouble() ?? 0.008,
      gainFactor: (json['gainFactor'] as num?)?.toDouble() ?? 1.0,
      learnedSubstitutions: rawSubs.map((k, v) => MapEntry(k, v.toString())),
      accuracyScore: (json['accuracyScore'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class VoiceCalibrationService {
  static const String ikhlasReferenceText =
      'قل هو الله أحد الله الصمد لم يلد ولم يولد ولم يكن له كفوا أحد';

  static VoiceProfile computeCalibrationFromSamples({
    required List<double> noiseRmsSamples,
    required List<double> speechRmsSamples,
    Map<String, String> learnedSubstitutions = const {},
    double accuracyScore = 1.0,
  }) {
    final noiseFloor = _median(noiseRmsSamples).clamp(0.0005, 0.02);
    final activeSpeech =
        speechRmsSamples.where((r) => r > noiseFloor * 1.5).toList();
    final speechMean = activeSpeech.isEmpty
        ? 0.06
        : (activeSpeech.reduce((a, b) => a + b) / activeSpeech.length)
            .clamp(0.01, 0.45);

    // Threshold sits safely above noise floor while catching quiet endings.
    final rawThreshold = (noiseFloor * 2.4 + speechMean * 0.16) / 2.0;
    final adaptiveThreshold =
        math.max(noiseFloor * 2.0, rawThreshold).clamp(0.004, 0.025);

    // Target RMS ~ 0.10 for optimal Whisper speech clarity.
    final gain = (0.10 / speechMean).clamp(1.0, 3.0);

    return VoiceProfile(
      isCalibrated: true,
      noiseFloorRms: noiseFloor,
      speechMeanRms: speechMean,
      adaptiveRmsThreshold: adaptiveThreshold,
      gainFactor: gain,
      learnedSubstitutions: Map.unmodifiable(learnedSubstitutions),
      accuracyScore: accuracyScore.clamp(0.0, 1.0),
    );
  }

  static double _median(List<double> values) {
    if (values.isEmpty) return 0.003;
    final sorted = [...values]..sort();
    final mid = sorted.length ~/ 2;
    if (sorted.length.isOdd) return sorted[mid];
    return (sorted[mid - 1] + sorted[mid]) / 2.0;
  }

  /// Applies linear gain to 16-bit little-endian PCM audio with hard-clipping protection.
  static Uint8List applyGainPcm16(Uint8List pcmBytes, double gainFactor) {
    if ((gainFactor - 1.0).abs() < 0.02 || pcmBytes.length < 2) {
      return pcmBytes;
    }
    final out = Uint8List.fromList(pcmBytes);
    final data = ByteData.sublistView(out);
    final count = out.length ~/ 2;
    for (var i = 0; i < count; i++) {
      final sample = data.getInt16(i * 2, Endian.little);
      final amplified = (sample * gainFactor).round().clamp(-32768, 32767);
      data.setInt16(i * 2, amplified, Endian.little);
    }
    return out;
  }

  /// Extracts close phonetic substitutions from Surah Al-Ikhlas calibration reading.
  static ({Map<String, String> substitutions, double accuracy})
      analyzeCalibrationTranscript(String recognizedRaw) {
    final refWords = ArabicNormalizer.normalize(ikhlasReferenceText)
        .split(' ')
        .where((w) => w.isNotEmpty)
        .toList();
    final recWords = ArabicNormalizer.normalize(recognizedRaw)
        .split(' ')
        .where((w) => w.isNotEmpty)
        .toList();

    if (refWords.isEmpty || recWords.isEmpty) {
      return (substitutions: const {}, accuracy: 0.0);
    }

    final substitutions = <String, String>{};
    var matchedCount = 0;

    final minLen = math.min(refWords.length, recWords.length);
    for (var i = 0; i < minLen; i++) {
      final ref = refWords[i];
      final rec = recWords[i];
      if (ref == rec) {
        matchedCount++;
        continue;
      }
      final dist = ArabicNormalizer.levenshtein(rec, ref);
      if (dist <= 2 && rec.length >= 2 && ref.length >= 2) {
        substitutions[rec] = ref;
        matchedCount++;
      }
    }

    final accuracy = (matchedCount / refWords.length).clamp(0.0, 1.0);
    return (substitutions: substitutions, accuracy: accuracy);
  }

  static String applySubstitutions(
    String recognizedRaw,
    Map<String, String> substitutions,
  ) {
    if (substitutions.isEmpty || recognizedRaw.trim().isEmpty) {
      return recognizedRaw;
    }
    final words = recognizedRaw.split(RegExp(r'\s+'));
    final mapped = words.map((w) {
      final norm = ArabicNormalizer.normalize(w);
      return substitutions[norm] ?? w;
    });
    return mapped.join(' ');
  }
}
