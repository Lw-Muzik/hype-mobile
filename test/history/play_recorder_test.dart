/// Turning what the player reports into one row of history per listen.
library;

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eq_app/data/library_database.dart';
import 'package:eq_app/data/library_repository.dart';
import 'package:eq_app/services/history/play_recorder.dart';

void main() {
  late LibraryDatabase db;
  late LibraryRepository repo;
  late PlayRecorder recorder;

  setUp(() {
    db = LibraryDatabase.forTesting(NativeDatabase.memory());
    repo = LibraryRepository(db);
    recorder = PlayRecorder(() => repo, nowSec: () => 1000);
  });

  tearDown(() async => db.close());

  Future<List<(int, int, bool)>> rows() async {
    await recorder.settled;
    final result = await db
        .customSelect('SELECT * FROM play_events ORDER BY id')
        .get();
    return [
      for (final r in result)
        (
          r.data['song_id'] as int,
          r.data['ms_played'] as int,
          r.data['completed'] == 1,
        ),
    ];
  }

  void begin({int id = 1, String title = 'Song', String? artist = 'Artist'}) =>
      recorder.begin(
        songId: id,
        durationMs: 200000,
        title: title,
        artist: artist,
      );

  /// The player reporting its position the way just_audio does, every 200 ms.
  void listen(int fromMs, int toMs, {bool repeating = false}) {
    for (var p = fromMs; p <= toMs; p += 200) {
      recorder.sample(p, repeating: repeating);
    }
  }

  test('counts the time heard, not the position reached', () async {
    begin();
    listen(0, 10000);
    listen(190000, 195000); // dragged most of the way along
    recorder.finish(livePositionMs: 195000);

    expect(await rows(), [(1, 15000, true)]);
  });

  test('a song left early is not completed', () async {
    begin();
    listen(0, 20000);
    recorder.finish(livePositionMs: 20000);

    expect(await rows(), [(1, 20000, false)]);
  });

  test('leaving the app mid-song does not cut the play short', () async {
    begin();
    listen(0, 5000);
    recorder.checkpoint(livePositionMs: 5000);
    expect(await rows(), [(1, 5000, false)]);

    listen(5200, 198000); // screen off, still playing
    recorder.checkpoint(livePositionMs: 198000);
    recorder.finish(livePositionMs: 198000);

    expect(await rows(), [(1, 198000, true)]);
  });

  test('a song that starts over on repeat is a second play', () async {
    begin();
    listen(0, 200000, repeating: true);
    expect(recorder.sample(0, repeating: true), isTrue);
    listen(200, 30000, repeating: true);
    recorder.finish(livePositionMs: 30000);

    expect(await rows(), [(1, 200000, true), (1, 30000, false)]);
  });

  test('without repeat, going back to the start is the same play', () async {
    begin();
    listen(0, 200000);
    expect(recorder.sample(0, repeating: false), isFalse);
    listen(200, 10000);
    recorder.finish(livePositionMs: 10000);

    expect(await rows(), hasLength(1));
  });

  test('another player taking over neither adds nor loses time', () async {
    begin();
    listen(0, 6000);
    recorder.rebase();
    listen(100000, 102000);
    recorder.finish(livePositionMs: 102000);

    expect(await rows(), [(1, 8000, false)]);
  });

  test('a gapless change that already reset the position keeps what was heard',
      () async {
    begin();
    listen(0, 199000);
    recorder.finish(livePositionMs: 100); // the next track's position

    expect(await rows(), [(1, 199000, true)]);
  });

  test('a track left at once is still recorded, as nothing heard', () async {
    begin();
    recorder.finish(livePositionMs: 0);

    expect(await rows(), [(1, 0, false)]);
  });

  test('finishing twice writes once', () async {
    begin();
    listen(0, 4000);
    recorder.finish(livePositionMs: 4000);
    recorder.finish(livePositionMs: 4000);

    expect(await rows(), hasLength(1));
  });

  // A change made by hand moves the screen first and loads second, so for a
  // moment (or for good, if the load is refused) the old track plays on.
  final before = Object(), after = Object();

  void hear(Object source, int fromMs, int toMs) {
    for (var p = fromMs; p <= toMs; p += 200) {
      recorder.sample(p, repeating: false, source: source);
    }
  }

  void beginWhilePlaying(Object source) => recorder.begin(
        songId: 2,
        durationMs: 200000,
        title: 'Next',
        outgoing: source,
      );

  test('the old track playing on while the new one loads is not counted',
      () async {
    beginWhilePlaying(before);
    hear(before, 100000, 140000);
    hear(after, 0, 4000);
    recorder.finish(livePositionMs: 4000, source: after);

    expect(await rows(), [(2, 4000, false)]);
  });

  test('a track the player never took is not recorded at all', () async {
    beginWhilePlaying(before);
    hear(before, 150000, 199000); // the data guard refused the new one
    recorder.checkpoint(livePositionMs: 199000, source: before);
    recorder.finish(livePositionMs: 199000, source: before);

    expect(await rows(), isEmpty);
  });

  test('a source missing for a moment does not count as the new track', () async {
    beginWhilePlaying(before);
    recorder.sample(0, repeating: false);
    hear(before, 100000, 110000);
    recorder.finish(livePositionMs: 110000, source: before);

    expect(await rows(), isEmpty);
  });

  test('saves as it goes, so a killed app keeps what was heard', () async {
    begin();
    listen(0, 70000);

    expect(await rows(), [(1, 60000, false)]); // no finish, no checkpoint
  });

  test('marks a track complete as it is heard to the end', () async {
    begin();
    listen(0, 191000);

    expect(await rows(), [(1, 190000, true)]);
  });

  void resume() => recorder.begin(
        songId: 1,
        durationMs: 200000,
        title: 'Song',
        resume: true,
      );

  test('a song resumed after the app was closed carries on the same listen',
      () async {
    begin();
    listen(0, 90000);
    recorder.checkpoint(livePositionMs: 90000); // then the app was killed
    await recorder.settled;

    recorder = PlayRecorder(() => repo, nowSec: () => 5000);
    resume();
    listen(90000, 198000);
    recorder.finish(livePositionMs: 198000);

    expect(await rows(), [(1, 198000, true)]);
  });

  test('resuming a song with nothing saved starts a listen', () async {
    resume();
    listen(50000, 60000);
    recorder.finish(livePositionMs: 60000);

    expect(await rows(), [(1, 10000, false)]);
  });

  test('resuming does not reopen a listen that was finished', () async {
    begin();
    listen(0, 199000);
    recorder.finish(livePositionMs: 199000);
    resume();
    listen(0, 4000);
    recorder.finish(livePositionMs: 4000);

    expect(await rows(), [(1, 199000, true), (1, 4000, false)]);
  });

  test('remembers what was playing so it can be named months later', () async {
    begin(id: 7, title: 'Last Last', artist: 'Burna Boy');
    await recorder.settled;

    final name = (await repo.trackNames({7}))[7]!;
    expect((name.title, name.artist, name.durationMs),
        ('Last Last', 'Burna Boy', 200000));
  });
}
