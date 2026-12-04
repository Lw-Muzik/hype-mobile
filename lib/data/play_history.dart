/// What the library hands back about past listening.
library;

/// One listen to one track.
class PlayRecord {
  const PlayRecord({
    required this.songId,
    required this.atSec,
    required this.msPlayed,
    required this.completed,
  });

  final int songId;

  /// Unix seconds when it started.
  final int atSec;

  /// How much of it was heard.
  final int msPlayed;
  final bool completed;
}

/// What a song id from the history refers to.
class TrackName {
  const TrackName({
    required this.title,
    this.artist,
    this.genre,
    this.durationMs = 0,
    this.artworkUrl,
    this.path,
  });

  final String title;
  final String? artist;
  final String? genre;

  /// Zero when unknown.
  final int durationMs;

  /// Cover art on the web, for streamed tracks.
  final String? artworkUrl;

  /// The file, for tracks in the library.
  final String? path;
}
