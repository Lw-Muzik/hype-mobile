/// The story pages: moving through them, fitting small screens, sharing.
library;

import 'dart:async';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eq_app/data/library_database.dart';
import 'package:eq_app/data/library_repository.dart';
import 'package:eq_app/data/play_history.dart';
import 'package:eq_app/pages/recap/recap_card.dart';
import 'package:eq_app/pages/recap/recap_page.dart';
import 'package:eq_app/pages/recap/recap_stories.dart';
import 'package:eq_app/services/recap/recap.dart';
import 'package:eq_app/services/recap/recap_loader.dart';

/// Ten days of listening: Burna Boy mostly, Tems some, late at night.
Recap _recap({bool named = true}) {
  final plays = <PlayRecord>[
    for (var d = 1; d <= 10; d++)
      for (var i = 0; i < (d == 4 ? 4 : 1); i++)
        PlayRecord(
          songId: d.isEven ? 2 : 1,
          atSec: DateTime(2026, 10, d, 23, i * 5).millisecondsSinceEpoch ~/ 1000,
          msPlayed: 180000,
          completed: true,
        ),
  ];
  const names = {
    1: TrackName(
        title: 'A very long song title that will need more than one line',
        artist: 'Burna Boy'),
    2: TrackName(title: 'Free Mind', artist: 'Tems'),
  };
  return buildRecap(
    year: 2026,
    plays: plays,
    names: named ? names : const {},
  )!;
}

const _ids = [
  'intro',
  'time',
  'top-song',
  'top-songs',
  'top-artist',
  'top-artists',
  'when',
  'habits',
  'summary',
];

Finder _page(String id) => find.byKey(ValueKey('recap-$id'));

void main() {
  Future<void> open(
    WidgetTester tester, {
    Recap? recap,
    Size size = const Size(390, 844),
    bool reducedMotion = false,
    double textScale = 1,
    Future<bool> Function(Uint8List png)? share,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reducedMotion,
            textScaler: TextScaler.linear(textScale),
          ),
          child: RecapPage(recap: recap ?? _recap(), share: share),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> tapAcross(WidgetTester tester, double fraction) async {
    final size = tester.view.physicalSize;
    // High up, clear of the things on a page that can be touched.
    await tester.tapAt(Offset(size.width * fraction, size.height * 0.2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(seconds: 1));
  }

  /// Taps Share and waits until [done]. Drawing the picture is real work that
  /// takes as long as the machine takes, so a fixed pause fails on a busy one.
  Future<void> shareAndWaitFor(WidgetTester tester, bool Function() done) async {
    await tester.runAsync(() async {
      await tester.tap(find.text('Share'));
      for (var i = 0; i < 1500 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
  }

  testWidgets('opens on the year and the stretch it covers', (tester) async {
    await open(tester);

    expect(_page('intro'), findsOneWidget);
    expect(find.textContaining('2026'), findsWidgets);
    expect(find.textContaining('1 Oct to 10 Oct'), findsOneWidget);
  });

  testWidgets('a single day of history is written once', (tester) async {
    final oneDay = buildRecap(
      year: 2026,
      plays: [
        for (var i = 0; i < 10; i++)
          PlayRecord(
            songId: 2,
            atSec:
                DateTime(2026, 12, 4, 15, i).millisecondsSinceEpoch ~/ 1000,
            msPlayed: 180000,
            completed: true,
          ),
      ],
      names: const {2: TrackName(title: 'Free Mind', artist: 'Tems')},
    )!;

    await open(tester, recap: oneDay, reducedMotion: true);
    expect(
      find.text('4 Dec, from what you played on this device.'),
      findsOneWidget,
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: FittedBox(child: RecapShareCard(recap: oneDay))),
    ));
    expect(find.text('4 Dec'), findsOneWidget);
  });

  testWidgets('a tap moves on, a tap on the left goes back', (tester) async {
    await open(tester);

    await tapAcross(tester, 0.8);
    expect(_page('time'), findsOneWidget);
    expect(find.text('39'), findsOneWidget); // 13 plays of 3 minutes

    await tapAcross(tester, 0.1);
    expect(_page('intro'), findsOneWidget);
  });

  testWidgets('turns the page by itself, but not while held', (tester) async {
    await open(tester);

    await tester.pump(RecapPage.pageDuration);
    await tester.pump(const Duration(seconds: 1));
    expect(_page('time'), findsOneWidget);

    final hold = await tester.startGesture(const Offset(300, 300));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(RecapPage.pageDuration * 2);
    expect(_page('time'), findsOneWidget);
    await hold.up();
  });

  testWidgets('waits for a tap when motion is turned down', (tester) async {
    await open(tester, reducedMotion: true);

    await tester.pump(RecapPage.pageDuration * 3);
    expect(_page('intro'), findsOneWidget);
  });

  for (final size in const [Size(320, 568), Size(844, 390), Size(800, 1280)]) {
    testWidgets('every page fits ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      await open(tester, size: size, reducedMotion: true);

      for (var i = 0; i < _ids.length; i++) {
        expect(_page(_ids[i]), findsOneWidget);
        expect(tester.takeException(), isNull, reason: _ids[i]);
        if (i < _ids.length - 1) await tapAcross(tester, 0.8);
      }
    });
  }

  testWidgets('leaves out the pages it has nothing for', (tester) async {
    await open(tester, recap: _recap(named: false), reducedMotion: true);

    final seen = <String>[];
    for (var i = 0; i < _ids.length; i++) {
      for (final id in _ids) {
        if (_page(id).evaluate().isNotEmpty && !seen.contains(id)) seen.add(id);
      }
      await tapAcross(tester, 0.8);
    }
    expect(seen, ['intro', 'time', 'when', 'habits', 'summary']);
  });

  testWidgets('the last page shares a picture of itself', (tester) async {
    Uint8List? shared;
    await open(
      tester,
      reducedMotion: true,
      share: (png) async {
        shared = png;
        return true;
      },
    );
    for (var i = 0; i < _ids.length - 1; i++) {
      await tapAcross(tester, 0.8);
    }

    await shareAndWaitFor(tester, () => shared != null);

    expect(shared?.sublist(1, 4), 'PNG'.codeUnits);
    expect(_page('summary'), findsOneWidget);
  });

  for (final (size, textScale) in const [
    (Size(390, 844), 1.0),
    (Size(320, 568), 2.0), // small phone, very large system text
    (Size(844, 390), 1.0), // sideways, where it is drawn smallest
  ]) {
    testWidgets('shares 2160 by 3840 from $size at text x$textScale',
        (tester) async {
      Uint8List? shared;
      await open(
        tester,
        size: size,
        textScale: textScale,
        reducedMotion: true,
        share: (png) async {
          shared = png;
          return true;
        },
      );
      for (var i = 0; i < _ids.length - 1; i++) {
        await tapAcross(tester, 0.8);
      }
      await shareAndWaitFor(tester, () => shared != null);

      // Width and height, as the PNG's own header gives them.
      final header = ByteData.sublistView(shared!);
      expect((header.getUint32(16), header.getUint32(20)), (2160, 3840));
    });
  }

  testWidgets('the shared picture holds five of each, however long',
      (tester) async {
    const long = 'A name far too long to fit across the picture in one line';
    final day = DateTime(2026, 12, 31);
    final full = Recap(
      year: 2026,
      from: DateTime(2026, 9, 28),
      to: day,
      totalMs: 9999999 * 60000,
      plays: 999999,
      songCount: 5,
      artistCount: 5,
      daysListened: 365,
      longestStreak: 365,
      topSongs: [
        for (var i = 0; i < 5; i++)
          RecapSong(songId: i, title: long, artist: long),
      ],
      topArtists: [for (var i = 0; i < 5; i++) RecapArtist(long)],
      hourMs: List.filled(24, 1),
      weekMs: const [1],
      peakHour: 0,
      listenerType: ListenerType.nightOwl,
      biggestDay: day,
      biggestDayMs: 1,
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(child: FittedBox(child: RecapShareCard(recap: full))),
      ),
    ));

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(RecapShareCard)), const Size(360, 640));
    // Long figures stay apart rather than running into one number.
    final minutes = tester.getRect(find.text('9,999,999'));
    final plays = tester.getRect(find.text('999,999'));
    expect(plays.left - minutes.right, greaterThan(8));
  });

  testWidgets('Share shows it is working until the sheet opens', (tester) async {
    final sheet = Completer<bool>();
    var asked = false;
    await open(
      tester,
      reducedMotion: true,
      share: (png) {
        asked = true;
        return sheet.future;
      },
    );
    for (var i = 0; i < _ids.length - 1; i++) {
      await tapAcross(tester, 0.8);
    }
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await shareAndWaitFor(tester, () => asked);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.runAsync(() async {
      sheet.complete(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('says so when sharing does not work', (tester) async {
    await open(tester, reducedMotion: true, share: (_) async => false);
    for (var i = 0; i < _ids.length - 1; i++) {
      await tapAcross(tester, 0.8);
    }

    final message = find.textContaining("Couldn't share");
    await shareAndWaitFor(tester, () => message.evaluate().isNotEmpty);

    expect(message, findsOneWidget);
  });

  testWidgets('the close button leaves', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => RecapPage(recap: _recap()),
            ),
          ),
          child: const Text('go'),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    expect(find.byType(RecapPage), findsNothing);
  });

  testWidgets('the card on For You names the year and opens', (tester) async {
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RecapCard(recap: _recap(), onTap: () => opened++),
      ),
    ));

    expect(find.text('Your 2026 Recap'), findsOneWidget);
    await tester.tap(find.byType(RecapCard));
    expect(opened, 1);
  });

  testWidgets('the card takes only the height it needs', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(child: RecapCard(recap: _recap(), onTap: () {})),
      ),
    ));

    expect(tester.getSize(find.byType(RecapCard)).height, lessThan(220));
  });

  testWidgets('the card title stays on one line on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [RecapCard(recap: _recap(), onTap: () {})]),
      ),
    ));

    expect(tester.getSize(find.text('Your 2026 Recap')).height, lessThan(40));
  });

  group('loading from the library database', () {
    late LibraryDatabase db;
    late LibraryRepository repo;

    setUp(() {
      db = LibraryDatabase.forTesting(NativeDatabase.memory());
      repo = LibraryRepository(db);
    });

    tearDown(() async => db.close());

    test('no history, no recap', () async {
      expect(await loadRecap(repo, now: DateTime(2026, 12, 4)), isNull);
    });

    test('this year only, with names', () async {
      await repo.upsertSongs([
        SongsCompanion.insert(
          id: const Value(1),
          data: '/music/1.mp3',
          title: const Value('Last Last'),
          artist: const Value('Burna Boy'),
          duration: const Value(200000),
        ),
      ]);
      for (final (year, count) in [(2025, 5), (2026, 12)]) {
        for (var i = 0; i < count; i++) {
          await repo.recordPlayEvent(
            songId: 1,
            atSec: DateTime(year, 11, 1 + i).millisecondsSinceEpoch ~/ 1000,
            msPlayed: 180000,
            completed: true,
          );
        }
      }

      final recap = await loadRecap(repo, now: DateTime(2026, 12, 4));

      expect((recap!.year, recap.plays), (2026, 12));
      expect(recap.topSongs.single.title, 'Last Last');
    });

    test('For You offers it in December, not in March', () async {
      for (var i = 0; i < 12; i++) {
        await repo.recordPlayEvent(
          songId: 1,
          atSec: DateTime(2026, 2, 1 + i).millisecondsSinceEpoch ~/ 1000,
          msPlayed: 180000,
          completed: true,
        );
      }

      final march = DateTime(2026, 3, 1);
      expect(await loadSeasonalRecap(repo, now: march), isNull);
      final december = DateTime(2026, 12, 4);
      expect((await loadSeasonalRecap(repo, now: december))?.plays, 12);
    });
  });
}
