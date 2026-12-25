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

  const TranscriptionResult({
    required this.text,
    required this.sourceLabel,
    required this.usedTarteelCloud,
  });
}

/// Hybrid AI Service:
/// 1. Uses Tarteel's open-source Whisper model (`tarteel-ai/whisper-base-ar-quran`)
///    via Hugging Face's free Inference API when audio bytes are provided & online.
/// 2. Always provides instant, 100% offline local speech + word-by-word alignment
///    fallback via [RecitationAligner].
class HybridTarteelAiService {
  static const String tarteelModelEndpoint =
      'https://api-inference.huggingface.co/models/tarteel-ai/whisper-base-ar-quran';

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

    try {
      final headers = <String, String>{
        'Content-Type': 'audio/wav',
      };
      if (huggingFaceToken != null && huggingFaceToken.trim().isNotEmpty) {
        headers['Authorization'] = 'Bearer ${huggingFaceToken.trim()}';
      }

      final response = await _client
          .post(
            Uri.parse(tarteelModelEndpoint),
            headers: headers,
            body: audioBytes,
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic> && decoded['text'] is String) {
          final tarteelText = (decoded['text'] as String).trim();
          if (tarteelText.isNotEmpty) {
            return TranscriptionResult(
              text: tarteelText,
              sourceLabel: 'Tarteel AI (whisper-base-ar-quran)',
              usedTarteelCloud: true,
            );
          }
        }
      }
    } catch (_) {
      // Seamless fallback to offline engine
    }

    return TranscriptionResult(
      text: localTranscriptFallback,
      sourceLabel: 'المحرك المحلي • دون إنترنت',
      usedTarteelCloud: false,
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
