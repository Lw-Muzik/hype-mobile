/// Reads this year's history out of the library and sums it up.
library;

import '../../data/library_repository.dart';
import 'recap.dart';

/// What For You offers: the recap in its season, nothing the rest of the year.
Future<Recap?> loadSeasonalRecap(LibraryRepository repo, {DateTime? now}) async {
  final moment = now ?? DateTime.now();
  return isRecapSeason(moment) ? loadRecap(repo, now: moment) : null;
}

/// The recap to show at [now], or null when there is too little history.
Future<Recap?> loadRecap(LibraryRepository repo, {DateTime? now}) async {
  final year = recapYear(now ?? DateTime.now());
  int seconds(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;

  final plays = await repo.playRecords(
    fromSec: seconds(DateTime(year)),
    toSec: seconds(DateTime(year + 1)),
  );
  if (plays.length < kRecapMinPlays) return null;
  final names = await repo.trackNames({for (final p in plays) p.songId});
  return buildRecap(year: year, plays: plays, names: names);
}
