/// The recap's soundtrack, wired to the real player.
///
/// It has a player of its own, so the queue, the notification and the
/// listening history all stay as they were. Nothing is downloaded to keep, a
/// cloud song plays only from a copy already saved, and streaming obeys the
/// data setting.
library;

import 'dart:async';
import 'dart:io';

import 'package:just_audio/just_audio.dart';

import '../../data/library_repository.dart';
import '../../data/streamed_track.dart';
import '../../helpers/audio_handler.dart';
import '../audio_focus_service.dart' show requestPlatformAudioFocus;
import '../cloud_cache_service.dart';
import '../streaming_data_guard.dart';
import '../ytmusic/yt_audio_source.dart';
import '../ytmusic/yt_repository.dart';
import 'recap.dart';
import 'recap_soundtrack.dart';

/// What to open to hear [song], or null when it cannot be had.
Future<AudioSource?> recapSource(
  RecapSong song, {
  required File? Function(int songId) cached,
  required Future<List<StreamedTrack>> Function() streamed,
  required Future<String> Function(String videoId) streamUrl,
  required bool Function() mayStream,
}) async {
  final path = song.path;
  if (path != null && path.startsWith('/')) {
    return File(path).existsSync() ? AudioSource.file(path) : null;
  }
  final saved = cached(song.songId);
  if (saved != null) return AudioSource.file(saved.path);

  for (final track in await streamed()) {
    if (track.songId != song.songId) continue;
    if (!mayStream()) return null;
    // Bounded: a page will not wait long for its song.
    final url = await streamUrl(track.videoId)
        .timeout(const Duration(seconds: 15));
    return ytAudioSource(url);
  }
  return null;
}

/// Pausing the listener's music for the recap, and starting it again only if
/// it was playing.
class ListenerHandover {
  ListenerHandover({
    required this.isPlaying,
    required this.pause,
    required this.play,
    required this.askFocus,
  });

  final bool Function() isPlaying;
  final Future<void> Function() pause;
  final Future<void> Function() play;

  /// The system's leave to make sound; refused during a call.
  final Future<bool> Function() askFocus;

  bool _wasPlaying = false;

  Future<void> takeOver() async {
    _wasPlaying = isPlaying();
    if (_wasPlaying) await pause();
    if (!await askFocus()) throw StateError('Audio focus was not granted');
  }

  Future<void> handBack() async {
    if (_wasPlaying) await play();
  }
}

class _JustAudioPreview implements PreviewPlayer {
  // Headers sent natively, as the main players do; focus is asked for by the
  // handover. Calls and unplugged headphones still pause it.
  final _player = AudioPlayer(
    handleAudioSessionActivation: false,
    useProxyForRequestHeaders: false,
  );

  @override
  Future<Duration?> load(AudioSource source) async {
    await _player.setLoopMode(LoopMode.one);
    return _player.setAudioSource(source);
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  // just_audio's play() completes only when playback stops.
  @override
  void play() => unawaited(_player.play());

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> dispose() => _player.dispose();
}

RecapSoundtrack recapSoundtrack({
  required HypeAudioHandler handler,
  required LibraryRepository repo,
  required CloudCacheService cache,
}) {
  final yours = ListenerHandover(
    isPlaying: () => handler.playing,
    pause: handler.pause,
    play: handler.play,
    askFocus: requestPlatformAudioFocus,
  );
  return RecapSoundtrack(
    player: _JustAudioPreview(),
    resolve: (song) => recapSource(
      song,
      cached: (id) => cache.isCached('$id') ? cache.cacheFile('$id') : null,
      streamed: repo.streamedTracks,
      streamUrl: (videoId) async =>
          (await YtMusicRepository.instance.audioTarget(videoId)).url,
      mayStream: () => StreamingDataGuard.instance.shouldBlockStream() == null,
    ),
    takeOver: yours.takeOver,
    handBack: yours.handBack,
    ownMusic: handler.playingStream,
  );
}
