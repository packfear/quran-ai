import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

class WhisperQuranService {
  static const String modelFileName = 'ggml-whisper-base-ar-quran-q8_0.bin';
  static const String modelDownloadUrl =
      'https://huggingface.co/lebiggy/whisper-base-ar-quran-ggml/resolve/main/ggml-whisper-base-ar-quran-q8_0.bin';

  final WhisperController _controller = WhisperController();

  Future<String> getModelPath() async {
    final dir = await getApplicationSupportDirectory();
    return '${dir.path}/$modelFileName';
  }

  Future<bool> isModelDownloaded() async {
    try {
      final path = await getModelPath();
      final file = File(path);
      return file.existsSync() && file.lengthSync() > 10 * 1024 * 1024;
    } catch (_) {
      return false;
    }
  }

  Future<void> deleteModel() async {
    final path = await getModelPath();
    final file = File(path);
    if (file.existsSync()) {
      await file.delete();
    }
  }

  Future<String> downloadModel({
    required void Function(double progress) onProgress,
  }) async {
    final path = await getModelPath();
    final tmpPath = '$path.tmp';
    final tmpFile = File(tmpPath);
    if (tmpFile.existsSync()) {
      await tmpFile.delete();
    }

    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(modelDownloadUrl));
      final response = await client.send(request);
      if (response.statusCode != 200) {
        throw Exception('فشل تحميل النموذج (${response.statusCode})');
      }

      final totalBytes = response.contentLength ?? 81768585;
      var receivedBytes = 0;
      final sink = tmpFile.openWrite();

      await for (final chunk in response.stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (totalBytes > 0) {
          onProgress((receivedBytes / totalBytes).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
      await sink.close();

      await tmpFile.rename(path);
      onProgress(1.0);
      return path;
    } finally {
      client.close();
    }
  }

  Future<WhisperLiveSession> startLiveSession({
    required Stream<Uint8List> pcm16Stream,
    String? initialPrompt,
  }) async {
    final modelPath = await getModelPath();
    return _controller.transcribeLive(
      modelPath: modelPath,
      pcm16Stream: pcm16Stream,
      lang: 'ar',
      initialPrompt: initialPrompt,
      suppressNonSpeechTokens: true,
      keepModelLoaded: true,
      gateRmsMin: 0.0012,
      gateVoiceRatio: 2.0,
    );
  }

  /// Slices cumulative Whisper transcript from [consumedWordCount] onward
  /// so completed ayahs are never re-evaluated.
  static String sliceUnconsumedWords(
    String cumulativeText,
    int consumedWordCount,
  ) {
    final trimmed = cumulativeText.trim();
    if (trimmed.isEmpty) return '';
    final words = trimmed.split(RegExp(r'\s+'));
    if (consumedWordCount <= 0) return trimmed;
    if (consumedWordCount >= words.length) return '';
    return words.sublist(consumedWordCount).join(' ');
  }
}
