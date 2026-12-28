import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:whisper_ggml/whisper_ggml.dart';
import 'package:quran_ai/data/services/voice_calibration_service.dart';

enum TarteelModelVariant {
  tiny,
  base;

  String get fileName => this == TarteelModelVariant.tiny
      ? 'tarteel-ai-whisper-tiny-ar-quran-ggml-q8_0.bin'
      : 'ggml-whisper-base-ar-quran-q8_0.bin';

  String get downloadUrl => this == TarteelModelVariant.tiny
      ? 'https://huggingface.co/ram-a-dhan/tarteel-whisper-quran-ggml/resolve/main/tarteel-ai-whisper-tiny-ar-quran-ggml-q8_0.bin'
      : 'https://huggingface.co/lebiggy/whisper-base-ar-quran-ggml/resolve/main/ggml-whisper-base-ar-quran-q8_0.bin';

  int get expectedBytes =>
      this == TarteelModelVariant.tiny ? 43537433 : 81768585;

  String get sizeLabel =>
      this == TarteelModelVariant.tiny ? '42 MB' : '81 MB';

  String get title => this == TarteelModelVariant.tiny
      ? 'ترتيل الخفيف (whisper-tiny-ar-quran)'
      : 'ترتيل الأساسي (whisper-base-ar-quran)';

  WhisperModel get whisperModel =>
      this == TarteelModelVariant.tiny ? WhisperModel.tiny : WhisperModel.base;
}

class TarteelChunkSession {
  static const int sampleRate = 16000;
  static const int bytesPerSample = 2;
  static const int bytesPerSecond = sampleRate * bytesPerSample;
  static const double defaultSpeechRmsThreshold = 0.008;
  static const int minSpeechBytes = 22400; // 0.7s
  static const int maxChunkBytes = 89600; // 2.8s
  static const int maxBufferedBytes = 144000; // 4.5s hard cap
  static const int overlapBytes = 11200; // 0.35s
  static const int silenceFlushMs = 320;

  final String modelPath;
  final String tempDirPath;
  final WhisperModel whisperModel;
  final String Function() promptProvider;
  final double speechRmsThreshold;
  final double gainFactor;
  final StreamController<String> _chunksController =
      StreamController<String>.broadcast();
  final BytesBuilder _buffer = BytesBuilder(copy: false);

  StreamSubscription<Uint8List>? _audioSub;
  bool _hasSpeech = false;
  int _silenceMs = 0;
  bool _isDecoding = false;
  bool _stopped = false;
  Future<void>? _activeDecodeFuture;
  int _chunkCounter = 0;

  TarteelChunkSession._({
    required this.modelPath,
    required this.tempDirPath,
    required this.whisperModel,
    required this.promptProvider,
    required this.speechRmsThreshold,
    required this.gainFactor,
  });

  Stream<String> get chunks => _chunksController.stream;

  void _attach(Stream<Uint8List> pcm16Stream) {
    _audioSub = pcm16Stream.listen(
      _onAudioData,
      onDone: () {
        stop();
      },
      onError: (Object e) {
        if (!_chunksController.isClosed) {
          _chunksController.addError(e);
        }
      },
    );
  }

  void _onAudioData(Uint8List data) {
    if (_stopped || data.isEmpty) return;

    final rms = WhisperQuranService.computePcm16Rms(data);
    final durationMs = (data.length * 1000) ~/ bytesPerSecond;

    if (rms >= speechRmsThreshold) {
      _hasSpeech = true;
      _silenceMs = 0;
    } else if (_hasSpeech) {
      _silenceMs += durationMs;
    }

    // Keep pre-speech buffer small so silence doesn't bloat the chunk.
    if (!_hasSpeech && _buffer.length > overlapBytes) {
      final current = _buffer.takeBytes();
      _buffer.add(current.sublist(current.length - overlapBytes));
    }

    _buffer.add(data);

    // Cap buffer if a decode takes longer than expected so lag never snowballs.
    if (_buffer.length > maxBufferedBytes) {
      final all = _buffer.takeBytes();
      _buffer.add(all.sublist(all.length - maxChunkBytes));
    }

    final shouldFlushOnPause = _hasSpeech &&
        _buffer.length >= minSpeechBytes &&
        _silenceMs >= silenceFlushMs;
    final shouldFlushOnLength = _hasSpeech && _buffer.length >= maxChunkBytes;

    if ((shouldFlushOnPause || shouldFlushOnLength) && !_isDecoding) {
      _flushAndDecode();
    }
  }

  void _flushAndDecode() {
    if (_stopped || _isDecoding || _buffer.length < 12800) return;

    final pcmBytes = _buffer.takeBytes();
    // Keep 0.35s overlap for the next phrase so boundary words aren't clipped.
    if (pcmBytes.length > overlapBytes) {
      _buffer.add(pcmBytes.sublist(pcmBytes.length - overlapBytes));
    }
    _hasSpeech = false;
    _silenceMs = 0;
    _isDecoding = true;

    _activeDecodeFuture = _decodePcm(pcmBytes).whenComplete(() {
      _isDecoding = false;
      if (!_stopped &&
          _hasSpeech &&
          (_buffer.length >= maxChunkBytes ||
              (_buffer.length >= minSpeechBytes &&
                  _silenceMs >= silenceFlushMs))) {
        _flushAndDecode();
      }
    });
  }

  Future<void> _decodePcm(Uint8List pcmBytes) async {
    final chunkId = ++_chunkCounter;
    final wavFile = File('$tempDirPath/tarteel_chunk_$chunkId.wav');
    try {
      final normalizedPcm =
          VoiceCalibrationService.applyGainPcm16(pcmBytes, gainFactor);
      final wavBytes = WhisperQuranService.buildWavBytes(normalizedPcm);
      await wavFile.writeAsBytes(wavBytes, flush: true);

      final whisper = Whisper(model: whisperModel);
      final response = await whisper.transcribe(
        transcribeRequest: TranscribeRequest(
          audio: wavFile.path,
          language: 'ar',
          isTranslate: false,
          isNoTimestamps: true,
          isRealtime: true,
          initialPrompt: promptProvider(),
          noContext: true,
          maxContext: 0,
          suppressNonSpeechTokens: true,
          keepModelLoaded: true,
        ),
        modelPath: modelPath,
      );

      final text = response.text.trim();
      if (text.isNotEmpty && !_chunksController.isClosed) {
        _chunksController.add(text);
      }
    } catch (e) {
      if (!_chunksController.isClosed) {
        _chunksController.addError(e);
      }
    } finally {
      try {
        if (await wavFile.exists()) {
          await wavFile.delete();
        }
      } catch (_) {}
    }
  }

  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    await _audioSub?.cancel();

    if (_activeDecodeFuture != null) {
      try {
        await _activeDecodeFuture;
      } catch (_) {}
    }

    if (_hasSpeech && _buffer.length >= 12800) {
      final remaining = _buffer.takeBytes();
      await _decodePcm(remaining);
    } else {
      _buffer.clear();
    }

    if (!_chunksController.isClosed) {
      await _chunksController.close();
    }
  }
}

class WhisperQuranService {
  static const String modelFileName = 'ggml-whisper-base-ar-quran-q8_0.bin';
  static const String modelDownloadUrl =
      'https://huggingface.co/lebiggy/whisper-base-ar-quran-ggml/resolve/main/ggml-whisper-base-ar-quran-q8_0.bin';

  final WhisperController _controller = WhisperController();

  Future<String> getModelPath({
    TarteelModelVariant variant = TarteelModelVariant.base,
  }) async {
    final dir = await getApplicationSupportDirectory();
    return '${dir.path}/${variant.fileName}';
  }

  Future<String> transcribeWav(
    String wavPath, {
    TarteelModelVariant variant = TarteelModelVariant.base,
    String? initialPrompt,
  }) async {
    final modelPath = await getModelPath(variant: variant);
    final whisper = Whisper(model: variant.whisperModel);
    final response = await whisper.transcribe(
      transcribeRequest: TranscribeRequest(
        audio: wavPath,
        language: 'ar',
        isTranslate: false,
        isNoTimestamps: true,
        isRealtime: false,
        initialPrompt: initialPrompt,
        noContext: true,
        maxContext: 0,
        suppressNonSpeechTokens: true,
        keepModelLoaded: true,
      ),
      modelPath: modelPath,
    );
    return response.text.trim();
  }

  Future<WhisperLiveSession> startLiveSession({
    required Stream<Uint8List> pcm16Stream,
    String? initialPrompt,
    TarteelModelVariant variant = TarteelModelVariant.base,
  }) async {
    final modelPath = await getModelPath(variant: variant);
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

  Future<bool> isModelDownloaded({
    TarteelModelVariant variant = TarteelModelVariant.base,
  }) async {
    try {
      final path = await getModelPath(variant: variant);
      final file = File(path);
      return file.existsSync() && file.lengthSync() > 10 * 1024 * 1024;
    } catch (_) {
      return false;
    }
  }

  Future<void> deleteModel({
    TarteelModelVariant variant = TarteelModelVariant.base,
  }) async {
    final path = await getModelPath(variant: variant);
    final file = File(path);
    if (file.existsSync()) {
      await file.delete();
    }
  }

  Future<String> downloadModel({
    required void Function(double progress) onProgress,
    TarteelModelVariant variant = TarteelModelVariant.base,
  }) async {
    final path = await getModelPath(variant: variant);
    final tmpPath = '$path.tmp';
    final tmpFile = File(tmpPath);
    if (tmpFile.existsSync()) {
      await tmpFile.delete();
    }

    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(variant.downloadUrl));
      final response = await client.send(request);
      if (response.statusCode != 200) {
        throw Exception('فشل تحميل النموذج (${response.statusCode})');
      }

      final totalBytes = response.contentLength ?? variant.expectedBytes;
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

  Future<TarteelChunkSession> startChunkedSession({
    required Stream<Uint8List> pcm16Stream,
    required String Function() promptProvider,
    TarteelModelVariant variant = TarteelModelVariant.base,
    double speechRmsThreshold = TarteelChunkSession.defaultSpeechRmsThreshold,
    double gainFactor = 1.0,
  }) async {
    final modelPath = await getModelPath(variant: variant);
    final tempDir = await getTemporaryDirectory();
    final session = TarteelChunkSession._(
      modelPath: modelPath,
      tempDirPath: tempDir.path,
      whisperModel: variant.whisperModel,
      promptProvider: promptProvider,
      speechRmsThreshold: speechRmsThreshold,
      gainFactor: gainFactor,
    );
    session._attach(pcm16Stream);
    return session;
  }

  /// Computes normalized RMS [0.0..1.0] for 16-bit little-endian PCM audio.
  static double computePcm16Rms(Uint8List pcmBytes) {
    final sampleCount = pcmBytes.length ~/ 2;
    if (sampleCount == 0) return 0.0;
    final byteData = ByteData.sublistView(pcmBytes);
    var sumSquares = 0.0;
    for (var i = 0; i < sampleCount; i++) {
      final sample = byteData.getInt16(i * 2, Endian.little) / 32768.0;
      sumSquares += sample * sample;
    }
    return math.sqrt(sumSquares / sampleCount);
  }

  /// Wraps raw 16kHz mono PCM16 bytes in a standard 44-byte RIFF/WAVE header.
  static Uint8List buildWavBytes(
    Uint8List pcm16Bytes, {
    int sampleRate = 16000,
    int channels = 1,
  }) {
    final byteRate = sampleRate * channels * 2;
    final blockAlign = channels * 2;
    final dataSize = pcm16Bytes.length;
    final totalSize = 44 + dataSize;
    final out = Uint8List(totalSize);
    final header = ByteData.sublistView(out, 0, 44);

    // "RIFF"
    out.setRange(0, 4, const [0x52, 0x49, 0x46, 0x46]);
    header.setUint32(4, 36 + dataSize, Endian.little);
    // "WAVE"
    out.setRange(8, 12, const [0x57, 0x41, 0x56, 0x45]);
    // "fmt "
    out.setRange(12, 16, const [0x66, 0x6D, 0x74, 0x20]);
    header.setUint32(16, 16, Endian.little); // PCM chunk size
    header.setUint16(20, 1, Endian.little); // PCM format
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, 16, Endian.little); // bits per sample
    // "data"
    out.setRange(36, 40, const [0x64, 0x61, 0x74, 0x61]);
    header.setUint32(40, dataSize, Endian.little);
    out.setRange(44, totalSize, pcm16Bytes);
    return out;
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
