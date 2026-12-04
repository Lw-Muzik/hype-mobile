/// The year in listening, worked out from history records.
///
/// Pure: no database, no clock. What counts:
///
/// * **time** is everything heard, skips included;
/// * a **play** is thirty seconds, or a short track heard to its end;
/// * the same title by the same artist is one song, however it was played.
library;

import 'dart:math';

import '../../data/play_history.dart';
import '../lyrics/lrclib_resolver.dart'
    show collapseWs, normalizeArtist, primaryArtist, stripFeat;

/// Fewer plays than this and there is nothing worth telling.
const kRecapMinPlays = 10;

const _playMs = 30000;
const _shortPlayMs = 10000;
const _repeatTimes = 3;
const _topCount = 5;

enum ListenerType { earlyBird, daytime, evening, nightOwl }

class RecapSong {
  RecapSong({
    required this.songId,
    required this.title,
    required this.artist,
    this.artworkUrl,
    this.path,
  });

  final int songId;
  final String title;

  /// Empty when unknown.
  final String artist;
  final String? artworkUrl;
  final String? path;
  int plays = 0;
  int ms = 0;
}

class RecapArtist {
  RecapArtist(this.name);

  final String name;
  int plays = 0;
  int ms = 0;
}

class RecapRepeat {
  const RecapRepeat({
    required this.song,
    required this.times,
    required this.day,
  });

  final RecapSong song;
  final int times;
  final DateTime day;
}

class Recap {
  const Recap({
    required this.year,
    required this.from,
    required this.to,
    required this.totalMs,
    required this.plays,
    required this.songCount,
    required this.artistCount,
    required this.daysListened,
    required this.longestStreak,
    required this.topSongs,
    required this.topArtists,
    required this.hourMs,
    required this.weekMs,
    required this.peakHour,
    required this.listenerType,
    required this.biggestDay,
    required this.biggestDayMs,
    this.onRepeat,
    this.topGenre,
  });

  final int year;

  /// First and last day with any listening.
  final DateTime from;
  final DateTime to;

  final int totalMs;
  final int plays;
  final int songCount;
  final int artistCount;
  final int daysListened;
  final int longestStreak;
  final List<RecapSong> topSongs;
  final List<RecapArtist> topArtists;

  /// Time heard in each hour of the day, 24 entries.
  final List<int> hourMs;

  /// Time heard in each week from [from].
  final List<int> weekMs;

  final int peakHour;
  final ListenerType listenerType;
  final DateTime biggestDay;
  final int biggestDayMs;
  final RecapRepeat? onRepeat;
  final String? topGenre;
}

/// Labels a download or a video adds to a title. "(Part 2)", "(Remix)" and
/// "(Live)" are not among them: those are different recordings.
final _bracketedLabel = RegExp(
  r'\s*[(\[{][^)\]}]*\b(official|video|audio|lyrics?|visuali[sz]er|hd|hq|4k|mv|'
  r'feat|ft|featuring)\b[^)\]}]*[)\]}]',
  caseSensitive: false,
);
final _trailingLabel = RegExp(
  r'\s+(official\s+(music\s+)?(video|audio|lyric\s+video|visualizer)|'
  r'lyrics?\s+video|lyrics|audio)$',
  caseSensitive: false,
);

/// A title as the recap shows it. Lyric search's cleaner is too eager for this:
/// it drops everything in brackets.
String _songTitle(String raw) {
  var title = stripFeat(raw.replaceAll(_bracketedLabel, ''));
  final pipe = title.indexOf('|');
  if (pipe > 0) title = title.substring(0, pipe);
  title = collapseWs(title.replaceAll(_trailingLabel, ''));
  return title.isEmpty ? raw.trim() : title;
}

/// The artist credit without its featured guests.
String _credit(String? raw) => stripFeat(normalizeArtist(raw ?? '')).trim();

/// January still looks back at the year just finished.
int recapYear(DateTime now) =>
    now.month == DateTime.january ? now.year - 1 : now.year;

/// A year in review belongs at the turn of the year, not on Home in March.
bool isRecapSeason(DateTime now) =>
    now.month == DateTime.december || now.month == DateTime.january;

/// The recap of [plays], or null when there is too little to tell.
Recap? buildRecap({
  required int year,
  required List<PlayRecord> plays,
  required Map<int, TrackName> names,
}) {
  final ordered = [...plays]..sort((a, b) => a.atSec.compareTo(b.atSec));

  final songs = <String, RecapSong>{};
  final artists = <String, RecapArtist>{};
  final genres = <String, int>{};
  final dayMs = <DateTime, int>{};
  final playedDays = <DateTime>{};
  final daySongs = <(DateTime, String), int>{};
  final hourMs = List<int>.filled(24, 0);
  var totalMs = 0;
  var counted = 0;
  var tagged = 0;

  // Band names have commas and ampersands in them, so a credit is only cut to
  // its first part when that part is someone also heard on their own.
  final credits = {
    for (final name in names.values) _credit(name.artist).toLowerCase(),
  };
  String artistOf(String? raw) {
    final full = _credit(raw);
    final first = primaryArtist(full);
    return credits.contains(first.toLowerCase()) ? first : full;
  }

  for (final record in ordered) {
    final name = names[record.songId];
    var ms = max(0, record.msPlayed);
    if (name != null && name.durationMs > 0) ms = min(ms, name.durationMs);

    final at = DateTime.fromMillisecondsSinceEpoch(record.atSec * 1000);
    final day = DateTime(at.year, at.month, at.day);
    totalMs += ms;
    hourMs[at.hour] += ms;
    dayMs[day] = (dayMs[day] ?? 0) + ms;

    final isPlay = ms >= _playMs || (record.completed && ms >= _shortPlayMs);
    if (!isPlay) continue;
    counted++;
    playedDays.add(day);
    if (name == null) continue;

    final genre = name.genre?.trim() ?? '';
    if (genre.isNotEmpty && genre.toLowerCase() != '<unknown>') {
      tagged++;
      genres[genre] = (genres[genre] ?? 0) + 1;
    }

    final title = _songTitle(name.title);
    if (title.isEmpty) continue;
    final artist = artistOf(name.artist);
    final key = '${title.toLowerCase()}\u0000${artist.toLowerCase()}';

    final song = songs[key] ??= RecapSong(
      songId: record.songId,
      title: title,
      artist: artist,
      artworkUrl: name.artworkUrl,
      path: name.path,
    );
    song.plays++;
    song.ms += ms;
    daySongs[(day, key)] = (daySongs[(day, key)] ?? 0) + 1;

    if (artist.isEmpty) continue;
    final tally = artists[artist.toLowerCase()] ??= RecapArtist(artist);
    tally.plays++;
    tally.ms += ms;
  }

  if (counted < kRecapMinPlays) return null;

  final topSongs = songs.values.toList()
    ..sort((a, b) => _rank(a.plays, a.ms, a.title, b.plays, b.ms, b.title));
  final topArtists = artists.values.toList()
    ..sort((a, b) => _rank(a.plays, a.ms, a.name, b.plays, b.ms, b.name));

  final from = dayMs.keys.reduce((a, b) => a.isBefore(b) ? a : b);
  final to = dayMs.keys.reduce((a, b) => a.isAfter(b) ? a : b);
  final weekMs = List<int>.filled(_daysBetween(from, to) ~/ 7 + 1, 0);
  for (final entry in dayMs.entries) {
    weekMs[_daysBetween(from, entry.key) ~/ 7] += entry.value;
  }

  final biggest = dayMs.entries.reduce((a, b) => b.value > a.value ? b : a);

  RecapRepeat? onRepeat;
  for (final entry in daySongs.entries) {
    if (entry.value < _repeatTimes || entry.value <= (onRepeat?.times ?? 0)) {
      continue;
    }
    final (day, key) = entry.key;
    onRepeat = RecapRepeat(song: songs[key]!, times: entry.value, day: day);
  }

  String? topGenre;
  if (tagged * 2 >= counted && genres.isNotEmpty) {
    topGenre =
        genres.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  var peakHour = 0;
  for (var h = 1; h < 24; h++) {
    if (hourMs[h] > hourMs[peakHour]) peakHour = h;
  }

  return Recap(
    year: year,
    from: from,
    to: to,
    totalMs: totalMs,
    plays: counted,
    songCount: songs.length,
    artistCount: artists.length,
    daysListened: playedDays.length,
    longestStreak: _longestStreak(playedDays),
    topSongs: topSongs.take(_topCount).toList(),
    topArtists: topArtists.take(_topCount).toList(),
    hourMs: hourMs,
    weekMs: weekMs,
    peakHour: peakHour,
    listenerType: _listenerType(hourMs),
    biggestDay: biggest.key,
    biggestDayMs: biggest.value,
    onRepeat: onRepeat,
    topGenre: topGenre,
  );
}

int _rank(int aPlays, int aMs, String a, int bPlays, int bMs, String b) {
  if (aPlays != bPlays) return bPlays - aPlays;
  if (aMs != bMs) return bMs - aMs;
  return a.compareTo(b);
}

/// Whole calendar days, unaffected by clock changes.
int _daysBetween(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day)
    .difference(DateTime.utc(a.year, a.month, a.day))
    .inDays;

int _longestStreak(Set<DateTime> days) {
  final ordered = days.toList()..sort();
  var best = 0;
  var run = 0;
  DateTime? previous;
  for (final day in ordered) {
    run = previous != null && _daysBetween(previous, day) == 1 ? run + 1 : 1;
    if (run > best) best = run;
    previous = day;
  }
  return best;
}

ListenerType _listenerType(List<int> hourMs) {
  int sum(Iterable<int> hours) =>
      hours.fold(0, (total, h) => total + hourMs[h]);
  final buckets = {
    ListenerType.earlyBird: sum([5, 6, 7, 8, 9, 10]),
    ListenerType.daytime: sum([11, 12, 13, 14, 15, 16]),
    ListenerType.evening: sum([17, 18, 19, 20, 21]),
    ListenerType.nightOwl: sum([22, 23, 0, 1, 2, 3, 4]),
  };
  return buckets.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}
