/// The music behind the recap: the listener's own top songs, on a player of its
/// own, so neither their queue nor their history changes.
///
/// Their music is paused only once there is something to play instead, and
/// handed back when the recap closes.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'recap.dart';

/// The little of a player the soundtrack needs.
abstract class PreviewPlayer {
  /// Opens [source]; its length when known.
  Future<Duration?> load(AudioSource source);
  Future<void> seek(Duration position);
  void play();
  Future<void> pause();
  Future<void> setVolume(double volume);
  Future<void> dispose();
}

/// Songs that suit the page called [page], best first. The others follow, so
/// one that cannot be opened has a stand-in.
List<RecapSong> songsFor(String page, Recap recap) {
  final top = recap.topSongs;
  if (top.isEmpty) return const [];
  RecapSong? nth(int i) => i < top.length ? top[i] : null;

  RecapSong? byTopArtist() {
    if (recap.topArtists.isEmpty) return null;
    final name = recap.topArtists.first.name.toLowerCase();
    for (final song in top) {
      if (song.artist.toLowerCase() == name) return song;
    }
    return null;
  }

  final first = switch (page) {
    // Not one of the three on offer, where there is another.
    'guess' => nth(3) ?? nth(1),
    // The top song is saved for its own page.
    'intro' || 'time' => nth(1),
    'top-artist' || 'top-artists' => byTopArtist(),
    'when' || 'habits' => recap.onRepeat?.song ?? nth(2),
    _ => nth(0),
  };
  return [
    if (first != null) first,
    for (final song in top)
      if (song.songId != first?.songId) song,
  ];
}

class RecapSoundtrack extends ChangeNotifier {
  RecapSoundtrack({
    required PreviewPlayer player,
    required Future<AudioSource?> Function(RecapSong song) resolve,
    required Future<void> Function() takeOver,
    required Future<void> Function() handBack,
    this.ownMusic,
    this.fade = const Duration(milliseconds: 400),
  })  : _player = player,
        _resolve = resolve,
        _takeOver = takeOver,
        _handBack = handBack;

  static const _fadeSteps = 8;

  final PreviewPlayer _player;
  final Future<AudioSource?> Function(RecapSong) _resolve;
  final Future<void> Function() _takeOver;
  final Future<void> Function() _handBack;
  final Duration fade;

  /// Whether the listener's own music is playing. Watched only once it has
  /// been paused to make way.
  final Stream<bool>? ownMusic;
  StreamSubscription<bool>? _ownMusicSub;

  RecapSong? _playing;
  Future<void>? _tookOver;
  int _request = 0;
  bool _muted = false;
  bool _held = false;
  bool _gaveWay = false;
  bool _closed = false;

  /// The song loaded, whether or not it is audible just now.
  RecapSong? get playing => _playing;

  bool get muted => _muted;

  /// The listener's own music has started, so this one has stopped for good.
  bool get gaveWay => _gaveWay;

  /// Whether there is a song here to mute or unmute.
  bool get available => _playing != null && !_gaveWay;

  /// Whether music is coming out.
  bool get sounding => _playing != null && !_muted && !_held && !_gaveWay;

  /// Plays the first of [candidates] that can be opened.
  Future<void> play(List<RecapSong> candidates) async {
    if (_closed || _gaveWay || candidates.isEmpty) return;
    final request = ++_request;
    bool stale() => request != _request || _closed || _gaveWay;

    for (final song in candidates) {
      if (_playing?.songId == song.songId) {
        // Already on. An overtaken change may have left it faded down.
        await _player.setVolume(1);
        return;
      }
      try {
        final source = await _resolve(song);
        if (stale()) return;
        if (source == null) continue;
        await _fadeTo(0, from: _playing == null ? 0 : 1, stale: stale);
        if (stale()) return;
        await (_tookOver ??= _takeOverAndWatch());
        if (stale()) return;
        // The player lets go of the old song whether or not this one opens.
        _playing = null;
        final length = await _player.load(source);
        if (stale()) return;
        // Into the song, where it is more likely to be recognised.
        if (length != null) await _player.seek(length * 0.3);
        if (stale()) return;
        _playing = song;
        _apply();
        notifyListeners();
        await _fadeTo(1, from: 0, stale: stale);
        return;
      } catch (e) {
        debugPrint('Recap song not played: $e');
        if (stale()) return;
      }
    }
    // Nothing opened, and an attempt may have cost us the last one.
    if (_playing == null) notifyListeners();
  }

  Future<void> _takeOverAndWatch() async {
    await _takeOver();
    if (_closed) return;
    // The first reports may still say "playing", from before the pause.
    _ownMusicSub = ownMusic?.skipWhile((playing) => playing).listen((playing) {
      if (playing) giveWay();
    });
  }

  void toggleMute() {
    _muted = !_muted;
    _apply();
    notifyListeners();
  }

  /// Silences while the page is held or the app is away.
  void hold(bool held) {
    if (_held == held) return;
    _held = held;
    _apply();
    notifyListeners();
  }

  /// The listener has started their own music: stay out of its way for good.
  void giveWay() {
    if (_gaveWay) return;
    _gaveWay = true;
    _apply();
    notifyListeners();
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _ownMusicSub?.cancel();
    await _player.dispose();
    final tookOver = _tookOver;
    if (tookOver == null) return;
    // Handing back before the pause has landed would leave their music paused.
    try {
      await tookOver;
    } catch (_) {
      // It may still have paused them before failing.
    }
    if (!_gaveWay) await _handBack();
  }

  void _apply() {
    if (_playing == null) return;
    if (sounding) {
      _player.play();
    } else {
      _player.pause();
    }
  }

  Future<void> _fadeTo(
    double target, {
    required double from,
    required bool Function() stale,
  }) async {
    if (fade == Duration.zero || from == target) {
      await _player.setVolume(target);
      return;
    }
    for (var i = 1; i <= _fadeSteps; i++) {
      await Future<void>.delayed(fade ~/ _fadeSteps);
      if (stale()) return;
      await _player.setVolume(from + (target - from) * i / _fadeSteps);
    }
  }
}
