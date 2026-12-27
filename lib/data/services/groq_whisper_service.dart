import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:quran_ai/data/services/whisper_quran_service.dart';

class GroqChunkSession {
  static const int sampleRate = 16000;
  static const int bytesPerSample = 2;
  static const int bytesPerSecond = sampleRate * bytesPerSample;
  static const double speechRmsThreshold = 0.008;
  static const int minSpeechBytes = 19200; // 0.6s
  static const int maxChunkBytes = 80000; // 2.5s
  static const int maxBufferedBytes = 128000; // 4.0s cap
  static const int overlapBytes = 9600; // 0.3s
  static const int silenceFlushMs = 280;

  final String apiKey;
  final String Function() promptProvider;
  final http.Client _client;
  final StreamController<String> _chunksController =
      StreamController<String>.broadcast();
  final BytesBuilder _buffer = BytesBuilder(copy: false);

  StreamSubscription<Uint8List>? _audioSub;
  bool _hasSpeech = false;
  int _silenceMs = 0;
  bool _isUploading = false;
  bool _stopped = false;
  Future<void>? _activeUploadFuture;

  GroqChunkSession._({
    required this.apiKey,
    required this.promptProvider,
    http.Client? client,
  }) : _client = client ?? http.Client();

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

    if (!_hasSpeech && _buffer.length > overlapBytes) {
      final current = _buffer.takeBytes();
      _buffer.add(current.sublist(current.length - overlapBytes));
    }

    _buffer.add(data);

    if (_buffer.length > maxBufferedBytes) {
      final all = _buffer.takeBytes();
      _buffer.add(all.sublist(all.length - maxChunkBytes));
    }

    final shouldFlushOnPause = _hasSpeech &&
        _buffer.length >= minSpeechBytes &&
        _silenceMs >= silenceFlushMs;
    final shouldFlushOnLength = _hasSpeech && _buffer.length >= maxChunkBytes;

    if ((shouldFlushOnPause || shouldFlushOnLength) && !_isUploading) {
      _flushAndUpload();
    }
  }

  void _flushAndUpload() {
    if (_stopped || _isUploading || _buffer.length < 12800) return;

    final pcmBytes = _buffer.takeBytes();
    if (pcmBytes.length > overlapBytes) {
      _buffer.add(pcmBytes.sublist(pcmBytes.length - overlapBytes));
    }
    _hasSpeech = false;
    _silenceMs = 0;
    _isUploading = true;

    _activeUploadFuture = _transcribePcm(pcmBytes).whenComplete(() {
      _isUploading = false;
      if (!_stopped &&
          _hasSpeech &&
          (_buffer.length >= maxChunkBytes ||
              (_buffer.length >= minSpeechBytes &&
                  _silenceMs >= silenceFlushMs))) {
        _flushAndUpload();
      }
    });
  }

  Future<void> _transcribePcm(Uint8List pcmBytes) async {
    try {
      final wavBytes = WhisperQuranService.buildWavBytes(pcmBytes);
      final req = http.MultipartRequest(
        'POST',
        Uri.parse(GroqWhisperService.endpointUrl),
      )
        ..headers['Authorization'] = 'Bearer $apiKey'
        ..fields['model'] = GroqWhisperService.modelName
        ..fields['language'] = 'ar'
        ..fields['response_format'] = 'json'
        ..fields['temperature'] = '0'
        ..fields['prompt'] = promptProvider()
        ..files.add(
          http.MultipartFile.fromBytes(
            'file',
            wavBytes,
            filename: 'recitation.wav',
          ),
        );

      final streamed =
          await _client.send(req).timeout(const Duration(seconds: 12));
      final body = await streamed.stream.bytesToString();

      if (streamed.statusCode == 401) {
        throw Exception('مفتاح Groq API غير صحيح. تحقق منه في الإعدادات.');
      }
      if (streamed.statusCode == 429) {
        throw Exception('تم تجاوز حد الطلبات المؤقت لـ Groq، أعد المحاولة بعد لحظة.');
      }
      if (streamed.statusCode != 200) {
        throw Exception('خطأ من Groq (${streamed.statusCode})');
      }

      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final text = ((decoded['text'] as String?) ?? '').trim();
      if (text.isNotEmpty && !_chunksController.isClosed) {
        _chunksController.add(text);
      }
    } catch (e) {
      if (!_chunksController.isClosed) {
        _chunksController.addError(e);
      }
    }
  }

  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    await _audioSub?.cancel();

    if (_activeUploadFuture != null) {
      try {
        await _activeUploadFuture;
      } catch (_) {}
    }

    if (_hasSpeech && _buffer.length >= 12800) {
      final remaining = _buffer.takeBytes();
      await _transcribePcm(remaining);
    } else {
      _buffer.clear();
    }

    _client.close();
    if (!_chunksController.isClosed) {
      await _chunksController.close();
    }
  }
}

class GroqWhisperService {
  static const String endpointUrl =
      'https://api.groq.com/openai/v1/audio/transcriptions';
  static const String modelName = 'whisper-large-v3-turbo';

  Future<GroqChunkSession> startChunkedSession({
    required String apiKey,
    required Stream<Uint8List> pcm16Stream,
    required String Function() promptProvider,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw Exception('يرجى إدخال مفتاح Groq API المجاني من الإعدادات أولاً.');
    }
    final session = GroqChunkSession._(
      apiKey: trimmedKey,
      promptProvider: promptProvider,
    );
    session._attach(pcm16Stream);
    return session;
  }
}
