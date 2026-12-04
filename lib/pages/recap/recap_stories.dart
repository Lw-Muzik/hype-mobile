/// What each page of the recap says. A page is left out when there is nothing
/// to say on it.
///
/// Each is a poster [kStoryWidth] wide; the screen scales it to fit, so no
/// phone, tablet or landscape view can overflow.
library;

import 'dart:math';

import 'package:flutter/material.dart';

import '../../services/recap/recap.dart';
import '../../Themes/app_fonts.dart';
import '../../themes/ember.dart';
import 'recap_bars.dart';
import 'recap_format.dart';
import 'recap_motion.dart';
import 'recap_play.dart';

const kStoryWidth = 340.0;

const _ink = Ember.ground;
const _paper = Ember.textPrimary;
const _gold = Ember.accent;

/// The green of the note in the logo.
const _green = Color(0xFF04B706);
const _night = Color(0xFF241B45);

class RecapStory {
  const RecapStory({
    required this.id,
    required this.ground,
    required this.ink,
    required this.motif,
    required this.build,
  });

  final String id;
  final Color ground;

  /// Text and controls on [ground].
  final Color ink;

  /// What turns behind it.
  final RecapMotif motif;

  /// [rise] runs 0 to 1 as the page arrives, for its bars.
  final Widget Function(double rise) build;
}

List<RecapStory> recapStories(Recap recap) => [
      RecapStory(
        id: 'intro',
        ground: _ink,
        ink: _paper,
        motif: RecapMotif.rings,
        build: (_) => _intro(recap),
      ),
      RecapStory(
        id: 'time',
        ground: _gold,
        ink: _ink,
        motif: RecapMotif.columns,
        build: (rise) => _time(recap, rise),
      ),
      if (recap.topSongs.length >= 3)
        RecapStory(
          id: 'guess',
          ground: _night,
          ink: _paper,
          motif: RecapMotif.rings,
          build: (_) => _guess(recap),
        ),
      if (recap.topSongs.isNotEmpty) ...[
        RecapStory(
          id: 'top-song',
          ground: _green,
          ink: _ink,
          motif: RecapMotif.rays,
          build: (_) => _topSong(recap.topSongs.first),
        ),
        RecapStory(
          id: 'top-songs',
          ground: _ink,
          ink: _paper,
          motif: RecapMotif.columns,
          build: (rise) => _ranking(
            title: 'Your top songs',
            ink: _paper,
            bar: _gold,
            rise: rise,
            rows: [
              for (final s in recap.topSongs) (s.title, s.artist, s.plays, s),
            ],
          ),
        ),
      ],
      if (recap.topArtists.isNotEmpty) ...[
        RecapStory(
          id: 'top-artist',
          ground: _paper,
          ink: _ink,
          motif: RecapMotif.rays,
          build: (_) => _topArtist(recap),
        ),
        RecapStory(
          id: 'top-artists',
          ground: _green,
          ink: _ink,
          motif: RecapMotif.columns,
          build: (rise) => _ranking(
            title: 'Your top artists',
            ink: _ink,
            bar: _ink,
            rise: rise,
            rows: [
              for (final a in recap.topArtists)
                (a.name, '', a.plays, _songBy(recap, a.name)),
            ],
          ),
        ),
      ],
      RecapStory(
        id: 'when',
        ground: _night,
        ink: _paper,
        motif: RecapMotif.rings,
        build: (rise) => _when(recap, rise),
      ),
      RecapStory(
        id: 'habits',
        ground: _gold,
        ink: _ink,
        motif: RecapMotif.columns,
        build: (rise) => _habits(recap, rise),
      ),
      // Drawn by the page itself, which has to photograph it.
      RecapStory(
        id: 'summary',
        ground: _gold,
        ink: _ink,
        motif: RecapMotif.rays,
        build: (_) => RecapShareCard(recap: recap),
      ),
    ];

/// The most played of the top songs by [artist], to play from their row.
RecapSong? _songBy(Recap recap, String artist) {
  final name = artist.toLowerCase();
  for (final song in recap.topSongs) {
    if (song.artist.toLowerCase() == name) return song;
  }
  return null;
}

/// Each block of a page arrives a beat after the one above it. Gaps do not
/// take a beat.
List<Widget> _arriving(List<Widget> children) {
  var order = 0;
  return [
    for (final child in children)
      child is SizedBox && child.child == null
          ? child
          : RecapEnter(order: order++, child: child),
  ];
}

Widget _poster(List<Widget> children) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: _arriving(children),
    );

Text _display(String text, double size, Color color, {int? maxLines}) => Text(
      text,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: AppFonts.displayStyle(
        fontSize: size,
        color: color,
        height: 1.02,
        letterSpacing: -size * 0.02,
      ),
    );

Text _body(String text, Color color, {double size = 17}) => Text(
      text,
      style: TextStyle(
        color: color,
        fontSize: size,
        height: 1.35,
        fontWeight: FontWeight.w500,
      ),
    );

Widget _intro(Recap recap) => _poster([
      Image.asset('assets/mark.png', width: 112, height: 112),
      const SizedBox(height: 32),
      _display('Your ${recap.year}\nRecap', 60, _paper),
      const SizedBox(height: 16),
      _body(
        '${daySpan(recap.from, recap.to)}, from what you played on this '
        'device.',
        _paper.withValues(alpha: 0.75),
      ),
      const SizedBox(height: 24),
      _body('Tap to go on. Hold to pause.', _gold, size: 15),
    ]);

Widget _time(Recap recap, double rise) {
  final minutes = recap.totalMs ~/ 60000;
  return _poster([
    _body('You listened for', _ink, size: 20),
    SizedBox(
      width: kStoryWidth,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        // Counts up as the page arrives.
        child: _display(thousands((minutes * rise).round()), 140, _ink),
      ),
    ),
    _display(minutes == 1 ? 'minute' : 'minutes', 40, _ink),
    const SizedBox(height: 16),
    _body(
      '${count(recap.plays, 'play')} across '
      '${count(recap.daysListened, 'day')}.',
      _ink,
    ),
    // Two or three bars say nothing a sentence didn't.
    if (recap.weekMs.length >= 4) ...[
      const SizedBox(height: 32),
      ScrubBars(
        barsKey: const ValueKey('recap-scrub-weeks'),
        values: recap.weekMs,
        width: kStoryWidth,
        height: 120,
        color: _ink,
        pickedColor: _paper,
        textColor: _ink,
        rise: rise,
        hint: 'Each bar is a week. Touch one.',
        labelFor: (week) {
          final from = recap.from;
          final start =
              DateTime(from.year, from.month, from.day + 7 * week);
          return 'Week of ${dayMonth(start)}: ${spoken(recap.weekMs[week])}';
        },
      ),
    ],
  ]);
}

Widget _guess(Recap recap) => _poster([
      _display('Which song did you play most?', 36, _paper),
      const SizedBox(height: 24),
      GuessSong(recap: recap, width: kStoryWidth),
    ]);

Widget _topSong(RecapSong song) => _poster([
      _body('Your top song', _ink, size: 20),
      const SizedBox(height: 20),
      SpinningRecord(label: RecapArtwork(song: song, side: 150, radius: 0)),
      const SizedBox(height: 24),
      _display(song.title, 38, _ink, maxLines: 3),
      if (song.artist.isNotEmpty) ...[
        const SizedBox(height: 8),
        _body(song.artist, _ink, size: 20),
      ],
      const SizedBox(height: 16),
      _body('Played ${count(song.plays, 'time')}.', _ink),
      const SizedBox(height: 8),
      _body('Spin the record.', _ink, size: 13),
    ]);

/// A numbered list with a level meter under each name, and a button to hear
/// each one that has a song.
Widget _ranking({
  required String title,
  required Color ink,
  required Color bar,
  required double rise,
  required List<(String, String, int, RecapSong?)> rows,
}) {
  final top = rows.first.$3;
  return _poster([
    _display(title, 32, ink),
    const SizedBox(height: 24),
    for (final (index, (name, detail, plays, song)) in rows.indexed) ...[
      SizedBox(
        width: kStoryWidth,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 36, child: _display('${index + 1}', 24, ink)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: ink.withValues(alpha: 0.7),
                        fontSize: 13,
                      ),
                    ),
                  const SizedBox(height: 8),
                  FractionallySizedBox(
                    widthFactor: (plays / top * rise).clamp(0.02, 1.0),
                    child: Container(height: 6, color: bar),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // Level with the middle of the button beside it.
            Padding(
              padding: EdgeInsets.only(top: song == null ? 0 : 13),
              child: _body(
                count(plays, 'play'),
                ink.withValues(alpha: 0.7),
                size: 13,
              ),
            ),
            if (song != null) PlaySongButton(song: song, color: ink),
          ],
        ),
      ),
      const SizedBox(height: 20),
    ],
  ]);
}

Widget _topArtist(Recap recap) {
  final artist = recap.topArtists.first;
  final song = _songBy(recap, artist.name);
  return _poster([
    // The cover of the song of theirs that was played most.
    if (song != null) ...[
      Transform.rotate(
        angle: -0.07,
        child: RecapArtwork(song: song, side: 210),
      ),
      const SizedBox(height: 32),
    ],
    _body('Your top artist', _ink, size: 20),
    const SizedBox(height: 12),
    SizedBox(
      width: kStoryWidth,
      child: _display(artist.name, 64, _ink, maxLines: 4),
    ),
    const SizedBox(height: 20),
    _body(
      '${count(artist.plays, 'play')}, ${spoken(artist.ms)} of listening.',
      _ink,
    ),
    if (recap.artistCount > 1) ...[
      const SizedBox(height: 4),
      _body('You played ${count(recap.artistCount, 'artist')} in all.', _ink),
    ],
    if (recap.topGenre != null) ...[
      const SizedBox(height: 4),
      _body('Your most played genre was ${recap.topGenre}.', _ink),
    ],
  ]);
}

Widget _when(Recap recap, double rise) {
  final type = switch (recap.listenerType) {
    ListenerType.earlyBird => 'Early bird',
    ListenerType.daytime => 'Daytime listener',
    ListenerType.evening => 'Evening listener',
    ListenerType.nightOwl => 'Night owl',
  };
  final label = TextStyle(color: _paper.withValues(alpha: 0.7), fontSize: 12);
  return _poster([
    SizedBox(width: kStoryWidth, child: _display(type, 52, _paper)),
    const SizedBox(height: 16),
    _body('Your busiest hour starts at ${clockHour(recap.peakHour)}.', _paper),
    const SizedBox(height: 40),
    ScrubBars(
      barsKey: const ValueKey('recap-scrub-hours'),
      values: recap.hourMs,
      width: kStoryWidth,
      height: 180,
      color: _paper.withValues(alpha: 0.35),
      pickedColor: _gold,
      textColor: _paper,
      highlight: recap.peakHour,
      rise: rise,
      hint: 'Run your finger along your day.',
      labelFor: (hour) => '${clockHour(hour)}: ${spoken(recap.hourMs[hour])}',
      axis: SizedBox(
        width: kStoryWidth,
        child: Row(
          children: [
            for (final hour in const ['Midnight', '6 am', 'Noon', '6 pm'])
              Expanded(child: Text(hour, style: label)),
          ],
        ),
      ),
    ),
  ]);
}

Widget _habits(Recap recap, double rise) {
  final repeat = recap.onRepeat;
  return _poster([
    _display(
      count(max(1, (recap.longestStreak * rise).round()), 'day'),
      76,
      _ink,
    ),
    _display(recap.longestStreak == 1 ? 'of music' : 'in a row', 40, _ink),
    const SizedBox(height: 16),
    _body('Your longest run of listening.', _ink),
    const SizedBox(height: 32),
    _body(
      'Your biggest day was ${longDay(recap.biggestDay)}, with '
      '${spoken(recap.biggestDayMs)} of music.',
      _ink,
      size: 20,
    ),
    if (repeat != null) ...[
      const SizedBox(height: 20),
      _body(
        'On ${longDay(repeat.day)} you played ${repeat.song.title} '
        '${count(repeat.times, 'time')}.',
        _ink,
        size: 20,
      ),
    ],
  ]);
}

/// The shared picture before it is enlarged: 9:16, the shape of a story.
const kShareSize = Size(360, 640);

/// How many times larger it is drawn for sharing: 2160 by 3840, twice what a
/// story shows, so it survives being shrunk and recompressed.
const kSharePixelRatio = 6.0;

/// The picture that gets shared. It stands alone: no link, no other service's
/// name or artwork.
class RecapShareCard extends StatelessWidget {
  const RecapShareCard({super.key, required this.recap});

  final Recap recap;

  @override
  Widget build(BuildContext context) {
    // The same picture from every phone, whatever its text size setting.
    return MediaQuery.withNoTextScaling(
      child: Container(
        width: kShareSize.width,
        height: kShareSize.height,
        color: _ink,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Image.asset(
                  'assets/mark.png',
                  width: 36,
                  height: 36,
                  filterQuality: FilterQuality.high,
                ),
                const SizedBox(width: 10),
                _display('Hype Muzik', 18, _paper),
              ],
            ),
            const SizedBox(height: 20),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: _display('My ${recap.year} Recap', 34, _paper),
            ),
            const SizedBox(height: 4),
            _body(
              daySpan(recap.from, recap.to),
              _paper.withValues(alpha: 0.6),
              size: 13,
            ),
            // Spare height is shared between the blocks.
            const Spacer(),
            const SizedBox(height: 12),
            // As wide as their numbers, shrinking together if that is too wide.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _figure(thousands(recap.totalMs ~/ 60000), 'minutes'),
                  const SizedBox(width: 28),
                  _figure(thousands(recap.plays), 'plays'),
                  const SizedBox(width: 28),
                  _figure('${recap.longestStreak}', 'day streak'),
                ],
              ),
            ),
            if (recap.topArtists.isNotEmpty)
              ..._list(
                  'Top artists', [for (final a in recap.topArtists) a.name]),
            if (recap.topSongs.isNotEmpty)
              ..._list('Top songs', [for (final s in recap.topSongs) s.title]),
            const Spacer(),
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              width: double.infinity,
              child: RecapBars(values: recap.hourMs, color: _gold),
            ),
          ],
        ),
      ),
    );
  }

  Widget _figure(String value, String label) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _display(value, 30, _gold),
          _body(label, _paper.withValues(alpha: 0.7), size: 12),
        ],
      );

  List<Widget> _list(String title, List<String> names) => [
        const SizedBox(height: 20),
        _body(title, _gold, size: 13),
        const SizedBox(height: 6),
        for (final (index, name) in names.indexed)
          Text(
            '${index + 1}  $name',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _paper,
              fontSize: 15,
              height: 1.5,
              fontWeight: FontWeight.w700,
            ),
          ),
      ];
}
