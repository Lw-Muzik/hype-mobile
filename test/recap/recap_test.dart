/// The recap's numbers, from plain history records. No database, no widgets.
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:eq_app/data/play_history.dart';
import 'package:eq_app/services/recap/recap.dart';

int _at(int month, int day, [int hour = 12, int minute = 0]) =>
    DateTime(2026, month, day, hour, minute).millisecondsSinceEpoch ~/ 1000;

PlayRecord _play(int songId, int atSec, {int ms = 180000, bool done = true}) =>
    PlayRecord(songId: songId, atSec: atSec, msPlayed: ms, completed: done);

const _names = {
  1: TrackName(title: 'Last Last', artist: 'Burna Boy', durationMs: 200000),
  2: TrackName(title: 'Free Mind', artist: 'Tems', durationMs: 200000),
  3: TrackName(title: 'Calm Down', artist: 'Rema', durationMs: 200000),
  4: TrackName(title: 'City Boys', artist: 'Burna Boy', durationMs: 200000),
  // The same song as 1, met again as a stream with a decorated title.
  5: TrackName(
      title: 'Last Last (Official Video)',
      artist: 'Burna Boy - Topic',
      durationMs: 200000),
  6: TrackName(title: 'Voice Note', artist: '<unknown>', durationMs: 200000),
};

/// [n] full plays of [songId], one a day from [month]/[day].
List<PlayRecord> _daily(int songId, int n, {int month = 10, int day = 1}) =>
    [for (var i = 0; i < n; i++) _play(songId, _at(month, day + i))];

Recap _build(List<PlayRecord> plays, {Map<int, TrackName> names = _names}) =>
    buildRecap(year: 2026, plays: plays, names: names)!;

void main() {
  test('too little history makes no recap', () {
    expect(
      buildRecap(year: 2026, plays: _daily(1, 9), names: _names),
      isNull,
    );
    expect(buildRecap(year: 2026, plays: const [], names: _names), isNull);
  });

  test('skips count as time heard but not as plays', () {
    final recap = _build([
      ..._daily(1, 10),
      _play(2, _at(10, 1, 13), ms: 5000, done: false),
    ]);

    expect(recap.plays, 10);
    expect(recap.totalMs, 10 * 180000 + 5000);
    expect(recap.topSongs.map((s) => s.title), ['Last Last']);
  });

  test('a short track heard to its end counts', () {
    final recap = _build([
      ..._daily(1, 9),
      _play(2, _at(10, 20), ms: 20000, done: true),
    ]);
    expect(recap.plays, 10);
  });

  test('no single record can claim more than the track lasts', () {
    final recap = _build([
      ..._daily(1, 9),
      _play(1, _at(10, 20), ms: 9000000),
    ]);
    expect(recap.totalMs, 9 * 180000 + 200000);
  });

  test('ranks songs and artists by plays', () {
    final recap = _build([
      ..._daily(2, 3),
      ..._daily(1, 6),
      ..._daily(4, 2),
      ..._daily(3, 4),
    ]);

    expect([for (final s in recap.topSongs) (s.title, s.plays)], [
      ('Last Last', 6),
      ('Calm Down', 4),
      ('Free Mind', 3),
      ('City Boys', 2),
    ]);
    expect([for (final a in recap.topArtists) (a.name, a.plays)], [
      ('Burna Boy', 8),
      ('Rema', 4),
      ('Tems', 3),
    ]);
    expect((recap.songCount, recap.artistCount), (4, 3));
  });

  test('the same song from two sources is one song', () {
    final recap = _build([..._daily(1, 6), ..._daily(5, 5, month: 11)]);

    expect(recap.topSongs.single.title, 'Last Last');
    expect(recap.topSongs.single.plays, 11);
    expect(recap.topArtists.single.name, 'Burna Boy');
  });

  TrackName track(String title, String artist) =>
      TrackName(title: title, artist: artist, durationMs: 200000);

  test('band names keep their commas and ampersands', () {
    final recap = _build(_daily(1, 10), names: {
      1: track('September', 'Earth, Wind & Fire'),
    });

    expect(recap.topArtists.single.name, 'Earth, Wind & Fire');
  });

  test('a collaboration counts for the artist also heard alone', () {
    final recap = _build([
      ..._daily(1, 6),
      ..._daily(2, 5, month: 11),
    ], names: {
      1: track('Last Last', 'Burna Boy'),
      2: track('Ballon D\'Or', 'Burna Boy, Wizkid feat. Someone'),
    });

    expect([for (final a in recap.topArtists) (a.name, a.plays)],
        [('Burna Boy', 11)]);
  });

  test('parts and remixes are different songs, video labels are not', () {
    final recap = _build([
      ..._daily(1, 5),
      ..._daily(2, 4, month: 11),
      ..._daily(3, 3, month: 12),
    ], names: {
      1: track('Interlude (Part 1)', 'Tems'),
      2: track('Interlude (Part 2)', 'Tems'),
      3: track('Interlude (Part 1) [Official Audio]', 'Tems'),
    });

    expect([for (final s in recap.topSongs) (s.title, s.plays)], [
      ('Interlude (Part 1)', 8),
      ('Interlude (Part 2)', 4),
    ]);
  });

  test('unknown artists and unnamed tracks are not ranked, but are heard', () {
    final recap = _build([
      ..._daily(1, 4),
      ..._daily(6, 5),
      ..._daily(777, 3), // nothing knows what this was
    ]);

    expect(recap.plays, 12);
    expect(recap.topArtists.map((a) => a.name), ['Burna Boy']);
    expect(recap.topSongs.map((s) => s.title), ['Voice Note', 'Last Last']);
    expect(recap.topSongs.first.artist, '');
  });

  test('says which stretch it covers', () {
    final recap = _build([..._daily(1, 10, month: 9, day: 5)]);

    expect(recap.from, DateTime(2026, 9, 5));
    expect(recap.to, DateTime(2026, 9, 14));
    expect(recap.daysListened, 10);
    expect(recap.weekMs, [7 * 180000, 3 * 180000]);
  });

  test('finds the longest run of days and the biggest day', () {
    final recap = _build([
      ..._daily(1, 4, day: 1),
      ..._daily(1, 6, day: 10),
      _play(2, _at(10, 12, 15)),
      _play(3, _at(10, 12, 16)),
    ]);

    expect(recap.longestStreak, 6);
    expect(recap.biggestDay, DateTime(2026, 10, 12));
    expect(recap.biggestDayMs, 3 * 180000);
  });

  test('finds the song played over and over in one day', () {
    final recap = _build([
      ..._daily(1, 10),
      for (var m = 0; m < 4; m++) _play(2, _at(11, 3, 20, m * 4)),
    ]);

    expect(recap.onRepeat!.song.title, 'Free Mind');
    expect(recap.onRepeat!.times, 4);
    expect(recap.onRepeat!.day, DateTime(2026, 11, 3));
  });

  test('nothing is on repeat when no day has three of a song', () {
    expect(_build(_daily(1, 10)).onRepeat, isNull);
  });

  test('knows when you listen', () {
    final recap = _build([
      for (var d = 1; d <= 7; d++) _play(1, _at(10, d, 23)),
      for (var d = 1; d <= 4; d++) _play(2, _at(10, d, 8)),
    ]);

    expect(recap.peakHour, 23);
    expect(recap.listenerType, ListenerType.nightOwl);
    expect(recap.hourMs[23], 7 * 180000);
    expect(recap.hourMs[8], 4 * 180000);
    expect(recap.hourMs, hasLength(24));
  });

  test('names a genre only when most plays are tagged', () {
    const tagged = {
      1: TrackName(title: 'A', artist: 'X', genre: 'Afrobeat'),
      2: TrackName(title: 'B', artist: 'Y'),
    };
    expect(_build(_daily(1, 10), names: tagged).topGenre, 'Afrobeat');
    expect(
      _build([..._daily(1, 3), ..._daily(2, 9)], names: tagged).topGenre,
      isNull,
    );
  });

  test('January looks back at the year just finished', () {
    expect(recapYear(DateTime(2026, 12, 4)), 2026);
    expect(recapYear(DateTime(2027, 1, 20)), 2026);
    expect(recapYear(DateTime(2027, 2, 1)), 2027);
  });

  test('the card is only offered in December and January', () {
    expect(isRecapSeason(DateTime(2026, 11, 30)), isFalse);
    expect(isRecapSeason(DateTime(2026, 12, 1)), isTrue);
    expect(isRecapSeason(DateTime(2027, 1, 31)), isTrue);
    expect(isRecapSeason(DateTime(2027, 2, 1)), isFalse);
    expect(isRecapSeason(DateTime(2027, 6, 15)), isFalse);
  });
}
