import 'package:just_audio/just_audio.dart';
import 'package:quran_ai/data/models/quran_models.dart';

class AudioPlayerService {
  final AudioPlayer _player = AudioPlayer();

  AudioPlayer get player => _player;

  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<int?> get currentIndexStream => _player.currentIndexStream;

  Future<void> playSurahFromAyah({
    required Reciter reciter,
    required Surah surah,
    required int startAyahIndex,
  }) async {
    final sources = surah.ayahs
        .map(
          (ayah) => AudioSource.uri(
            Uri.parse(reciter.audioUrlFor(surah.id, ayah.numberInSurah)),
          ),
        )
        .toList();

    final playlist = ConcatenatingAudioSource(children: sources);
    await _player.setAudioSource(
      playlist,
      initialIndex: startAyahIndex.clamp(0, sources.length - 1),
    );
    await _player.play();
  }

  Future<void> pause() => _player.pause();
  Future<void> resume() => _player.play();
  Future<void> stop() => _player.stop();
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  void dispose() {
    _player.dispose();
  }
}
