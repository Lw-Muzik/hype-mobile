/// Naming what was played, long after the library or the stream has moved on.
library;

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eq_app/data/library_database.dart';
import 'package:eq_app/data/library_repository.dart';
import 'package:eq_app/data/streamed_track.dart';

const _day = 86400;

void main() {
  late LibraryDatabase db;
  late LibraryRepository repo;

  setUp(() {
    db = LibraryDatabase.forTesting(NativeDatabase.memory());
    repo = LibraryRepository(db);
  });

  tearDown(() async => db.close());

  Future<void> addSong(int id, String title) => repo.upsertSongs([
        SongsCompanion.insert(
          id: Value(id),
          data: '/music/$id.mp3',
          title: Value(title),
          artist: const Value('Library Artist'),
          genre: const Value('Afrobeat'),
          duration: const Value(180000),
        ),
      ]);

  Future<void> play(int songId, int atSec) => repo.recordPlayEvent(
        songId: songId,
        atSec: atSec,
        msPlayed: 60000,
        completed: false,
      );

  test('a file in the library is named from the library', () async {
    await addSong(1, 'On Disk');

    final name = (await repo.trackNames({1}))[1]!;
    expect(name.title, 'On Disk');
    expect(name.artist, 'Library Artist');
    expect(name.genre, 'Afrobeat');
    expect(name.path, '/music/1.mp3');
  });

  test('a track the library does not hold is named from memory', () async {
    await repo.rememberPlayed(
      songId: 99,
      title: 'From the Drive',
      artist: 'Tems',
      artworkUrl: 'https://img/99.jpg',
      durationMs: 150000,
    );

    final name = (await repo.trackNames({99}))[99]!;
    expect((name.title, name.artist, name.artworkUrl, name.durationMs),
        ('From the Drive', 'Tems', 'https://img/99.jpg', 150000));
  });

  test('current tags win over the remembered name', () async {
    await repo.rememberPlayed(songId: 1, title: 'Old Tag', durationMs: 1);
    await addSong(1, 'Fixed Tag');

    expect((await repo.trackNames({1}))[1]!.title, 'Fixed Tag');
  });

  test('streams played before names were remembered are still named', () async {
    await repo.rememberStreamed(const StreamedTrack(
      videoId: 'abc',
      songId: 5,
      title: 'Older Stream',
      artist: 'Rema',
      thumbnail: 'https://img/abc.jpg',
      durationMs: 200000,
      lastPlayedSec: 10,
    ));

    final name = (await repo.trackNames({5}))[5]!;
    expect((name.title, name.artist, name.artworkUrl),
        ('Older Stream', 'Rema', 'https://img/abc.jpg'));
  });

  test('an id nothing knows is simply absent', () async {
    expect(await repo.trackNames({404}), isEmpty);
    expect(await repo.trackNames({}), isEmpty);
  });

  test('pruning forgets names that no history refers to', () async {
    final now = 1000 * _day;
    await repo.rememberPlayed(songId: 1, title: 'Long Ago', durationMs: 1);
    await repo.rememberPlayed(songId: 2, title: 'Recent', durationMs: 1);
    await play(1, now - 500 * _day);
    await play(2, now - 5 * _day);

    await repo.prunePlayEvents(now);

    expect((await repo.trackNames({1, 2})).keys, [2]);
  });

  test('history is read back for a stretch of time, oldest first', () async {
    await play(1, 50);
    await play(2, 200);
    await play(3, 100);
    await play(4, 300);

    final records = await repo.playRecords(fromSec: 100, toSec: 300);

    expect([for (final r in records) r.songId], [3, 2]);
    expect((records.first.atSec, records.first.msPlayed, records.first.completed),
        (100, 60000, false));
  });
}
