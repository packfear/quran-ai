import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:quran_ai/core/utils/arabic_normalizer.dart';

enum AiEngineMode {
  localOffline,
  hybridTarteel,
}

class TranscriptionResult {
  final String text;
  final String sourceLabel;
  final bool usedTarteelCloud;
  final String? errorMessage;

  const TranscriptionResult({
    required this.text,
    required this.sourceLabel,
    required this.usedTarteelCloud,
    this.errorMessage,
  });
}

/// Hybrid AI Service:
/// 1. Uses Tarteel's open-source Whisper model (`tarteel-ai/whisper-base-ar-quran`)
///    via Hugging Face's Inference Router (`router.huggingface.co/hf-inference/models/...`)
///    with automatic fallback to `openai/whisper-large-v3-turbo` if unavailable.
/// 2. Always provides instant, 100% offline local alignment via [RecitationAligner].
class HybridTarteelAiService {
  static const String tarteelModelEndpoint =
      'https://router.huggingface.co/hf-inference/models/tarteel-ai/whisper-base-ar-quran';
  static const String fallbackWhisperEndpoint =
      'https://router.huggingface.co/hf-inference/models/openai/whisper-large-v3-turbo';

  final http.Client _client;

  HybridTarteelAiService({http.Client? client})
      : _client = client ?? http.Client();

  Future<TranscriptionResult> transcribeWithTarteelOrFallback({
    required Uint8List? audioBytes,
    required String localTranscriptFallback,
    String? huggingFaceToken,
    AiEngineMode mode = AiEngineMode.hybridTarteel,
  }) async {
    if (mode == AiEngineMode.localOffline ||
        audioBytes == null ||
        audioBytes.isEmpty) {
      return TranscriptionResult(
        text: localTranscriptFallback,
        sourceLabel: 'المحرك المحلي • دون إنترنت',
        usedTarteelCloud: false,
      );
    }

    final token = huggingFaceToken?.trim() ?? '';
    if (token.isEmpty) {
      return TranscriptionResult(
        text: localTranscriptFallback,
        sourceLabel: 'المحرك المحلي (أضف رمز Hugging Face لتفعيل Tarteel السحابي)',
        usedTarteelCloud: false,
      );
    }

    final headers = <String, String>{
      'Content-Type': 'audio/wav',
      'Authorization': 'Bearer $token',
    };

    String? lastError;

    for (final entry in [
      (tarteelModelEndpoint, 'Tarteel AI (whisper-base-ar-quran)'),
      (fallbackWhisperEndpoint, 'Whisper Arabic (Hugging Face)'),
    ]) {
      final url = entry.$1;
      final label = entry.$2;
      try {
        final response = await _client
            .post(
              Uri.parse(url),
              headers: headers,
              body: audioBytes,
            )
            .timeout(const Duration(seconds: 20));

        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic> && decoded['text'] is String) {
            final text = (decoded['text'] as String).trim();
            if (text.isNotEmpty) {
              return TranscriptionResult(
                text: text,
                sourceLabel: label,
                usedTarteelCloud: true,
              );
            }
          }
        } else if (response.statusCode == 401 || response.statusCode == 403) {
          lastError = 'رمز Hugging Face غير صالح أو منتهي (${response.statusCode})';
          break;
        } else if (response.statusCode == 503) {
          lastError = 'النموذج قيد التحميل على Hugging Face، أعد المحاولة خلال ثوانٍ';
        } else {
          lastError = 'تعذّر الاتصال بالنموذج (${response.statusCode})';
        }
      } catch (e) {
        lastError = 'تعذّر الاتصال بالإنترنت أو انتهت المهلة';
      }
    }

    return TranscriptionResult(
      text: localTranscriptFallback,
      sourceLabel: lastError ?? 'المحرك المحلي • دون إنترنت',
      usedTarteelCloud: false,
      errorMessage: lastError,
    );
  }

  List<WordAlignmentResult> evaluateRecitation({
    required String expectedUthmaniText,
    required String spokenText,
  }) {
    return RecitationAligner.align(
      expectedUthmaniText: expectedUthmaniText,
      spokenText: spokenText,
    );
  }
}
