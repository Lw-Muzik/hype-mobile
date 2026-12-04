/// How long listening history is kept, and what Daily Mixes are allowed to see.
///
/// The two used to be one number: pruning at ninety days was also what stopped
/// old taste colouring a mix. A year recap needs the year, so they are now two.
library;

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eq_app/data/library_database.dart';
import 'package:eq_app/data/library_repository.dart';

const _day = 86400;

void main() {
  late LibraryDatabase db;
  late LibraryRepository repo;
  final now = DateTime(2026, 12, 4, 12).millisecondsSinceEpoch ~/ 1000;
  final since = now - kTasteWindowDays * _day;

  setUp(() {
    db = LibraryDatabase.forTesting(NativeDatabase.memory());
    repo = LibraryRepository(db);
  });

  tearDown(() async => db.close());

  Future<void> play(int songId, {required int daysAgo}) => repo.recordPlayEvent(
        songId: songId,
        atSec: now - daysAgo * _day,
        msPlayed: 180000,
        completed: true,
      );

  test('a play from the start of the year is still there in December',
      () async {
    await play(1, daysAgo: 338);
    await repo.prunePlayEvents(now);
    expect(await repo.playEventCount(), 1);
  });

  test('history older than four hundred days is dropped', () async {
    await play(1, daysAgo: 401);
    await play(1, daysAgo: 399);
    await repo.prunePlayEvents(now);
    expect(await repo.playEventCount(), 1);
  });

  test('every taste query can be limited to the taste window', () async {
    await repo.upsertSongs([
      for (final id in [1, 2])
        SongsCompanion.insert(
          id: Value(id),
          data: '/music/$id.mp3',
          duration: const Value(200000),
        ),
    ]);
    await play(1, daysAgo: 200);
    await play(2, daysAgo: 10);

    expect((await repo.playStats(sinceSec: since)).keys, [2]);
    expect((await repo.playHours(sinceSec: since)).keys, [2]);
    expect(
      (await repo.playStatsFor({1: 200000, 2: 200000}, sinceSec: since)).keys,
      [2],
    );
  });

  test('the taste window stays the ninety days the mixes were built for', () {
    expect(kTasteWindowDays, 90);
  });
}
