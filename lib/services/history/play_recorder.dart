/// Turns what the player reports into one row of listening history per listen.
///
/// Kept apart from the controller so the rules can be tested without a player:
///
/// * time **heard** is what counts, so dragging along a track adds nothing;
/// * the old track playing on while a new one loads counts for neither;
/// * the play is saved as it goes, so being killed loses seconds, not songs;
/// * a track that starts over on repeat is a second play.
library;

import 'package:flutter/foundation.dart';

import '../../data/library_repository.dart';

/// A larger jump between two position reports is a seek, not listening. The
/// player reports at least every 200 ms.
const kMaxStepMs = 5000;

/// How close to the end, then to the start, reads as "it started over".
const kReplayEdgeMs = 5000;

/// How much listening may be lost if the app dies without a word.
const kSaveEveryMs = 30000;

const _completedFraction = 0.95;

class _Play {
  _Play({
    required this.songId,
    required this.durationMs,
    required this.atSec,
    this.outgoing,
  });

  final int songId;
  final int durationMs;
  final int atSec;
  int heardMs = 0;

  /// What the player was still holding when this track became current. Null
  /// once the player has taken the new one.
  Object? outgoing;

  /// What [heardMs] and the completion were when last saved.
  int savedMs = 0;
  bool savedComplete = false;

  /// The last position reported, or null when the next report is a new
  /// starting point.
  int? lastMs;

  /// Set once the row exists. Only ever touched from the write queue.
  int? rowId;

  /// Heard before the app was closed, for a listen being carried on. Only ever
  /// touched from the write queue.
  int baseMs = 0;
}

class PlayRecorder {
  PlayRecorder(this._repository, {int Function()? nowSec})
      : _nowSec = nowSec ?? _systemNowSec;

  static int _systemNowSec() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  final LibraryRepository? Function() _repository;
  final int Function() _nowSec;
  _Play? _play;
  Future<void> _writes = Future<void>.value();

  /// Completes when everything asked for so far has been written.
  Future<void> get settled => _writes;

  /// A track has become current. [finish] the previous one first.
  ///
  /// [outgoing] is what the player is holding if it has not taken the new track
  /// yet: nothing is counted until it holds something else. [resume] carries on
  /// the song's unfinished listen, for a track picked up after a relaunch.
  void begin({
    required int songId,
    required int durationMs,
    required String title,
    String? artist,
    String? artworkUrl,
    Object? outgoing,
    bool resume = false,
  }) {
    final play = _play = _Play(
      songId: songId,
      durationMs: durationMs,
      atSec: _nowSec(),
      outgoing: outgoing,
    );
    // Queued ahead of every write of this play, so they all see the result.
    if (resume) {
      _enqueue((repo) async {
        final earlier = await repo.unfinishedPlay(songId);
        if (earlier == null) return;
        play.rowId = earlier.id;
        play.baseMs = earlier.msPlayed;
      });
    }
    _enqueue(
      (repo) => repo.rememberPlayed(
        songId: songId,
        title: title,
        artist: artist,
        artworkUrl: artworkUrl,
        durationMs: durationMs,
      ),
    );
  }

  /// The player's position, and the [source] it is a position in. Returns true
  /// when the same track has just started over, which has been recorded as a
  /// new play.
  bool sample(int positionMs, {required bool repeating, Object? source}) {
    final play = _play;
    if (play == null || !_holds(play, source)) return false;
    final last = play.lastMs;
    if (repeating && last != null && _startedOver(play, last, positionMs)) {
      _write(play, last);
      _play = _Play(
        songId: play.songId,
        durationMs: play.durationMs,
        atSec: _nowSec(),
      )..lastMs = positionMs;
      return true;
    }
    _advance(play, positionMs);
    final reachedEnd = !play.savedComplete && _isComplete(play, positionMs);
    if (reachedEnd || play.heardMs - play.savedMs >= kSaveEveryMs) {
      _write(play, positionMs);
    }
    return false;
  }

  /// The next position comes from somewhere else (another player took over).
  void rebase() => _play?.lastMs = null;

  /// Saves the play so far and keeps counting.
  void checkpoint({required int livePositionMs, Object? source}) {
    final play = _play;
    if (play == null || !_holds(play, source)) return;
    // A gapless change has already reset the live position by the time it is
    // noticed, so the furthest of the two is the one that saw more.
    final last = play.lastMs ?? 0;
    final reached = livePositionMs > last ? livePositionMs : last;
    _advance(play, livePositionMs);
    _write(play, reached);
  }

  /// The track is no longer current. A track the player never took leaves no
  /// row: it was not played, nor skipped after a listen.
  void finish({required int livePositionMs, Object? source}) {
    checkpoint(livePositionMs: livePositionMs, source: source);
    _play = null;
  }

  bool _holds(_Play play, Object? source) {
    final outgoing = play.outgoing;
    if (outgoing == null) return true;
    if (source == null || identical(source, outgoing)) return false;
    play.outgoing = null;
    return true;
  }

  bool _isComplete(_Play play, int reachedMs) {
    final enough = play.durationMs * _completedFraction;
    return play.durationMs > 0 &&
        (reachedMs >= enough || play.heardMs >= enough);
  }

  bool _startedOver(_Play play, int last, int position) =>
      play.durationMs > 0 &&
      play.heardMs >= kReplayEdgeMs &&
      last >= play.durationMs - kReplayEdgeMs &&
      position <= kReplayEdgeMs;

  void _advance(_Play play, int positionMs) {
    final last = play.lastMs;
    if (last != null) {
      final step = positionMs - last;
      if (step > 0 && step <= kMaxStepMs) play.heardMs += step;
    }
    play.lastMs = positionMs;
  }

  void _write(_Play play, int reachedMs) {
    final heard = play.heardMs;
    final completed = _isComplete(play, reachedMs);
    play.savedMs = heard;
    play.savedComplete = completed;
    _enqueue((repo) async {
      final total = play.baseMs + heard;
      final done = completed ||
          (play.durationMs > 0 && total >= play.durationMs * _completedFraction);
      final id = play.rowId;
      if (id == null) {
        play.rowId = await repo.recordPlayEvent(
          songId: play.songId,
          atSec: play.atSec,
          msPlayed: total,
          completed: done,
        );
      } else {
        await repo.updatePlayEvent(id, msPlayed: total, completed: done);
      }
    });
  }

  /// One write at a time, in order. A failed write costs that write only.
  void _enqueue(Future<void> Function(LibraryRepository repo) job) {
    final repo = _repository();
    if (repo == null) return;
    _writes = _writes.then((_) => job(repo)).catchError((Object e) {
      debugPrint('Listening history not saved: $e');
    });
  }
}
