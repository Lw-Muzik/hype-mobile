/// The recap as something you play with: its music, the guessing game, the
/// record, and the bars you can run a finger along.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eq_app/data/play_history.dart';
import 'package:eq_app/pages/recap/recap_page.dart';
import 'package:eq_app/services/recap/recap.dart';
import 'package:eq_app/services/recap/recap_soundtrack.dart';

import 'fake_preview_player.dart';

/// Three songs played [plays] times each, one a day, late at night.
Recap _recap({
  List<int> plays = const [6, 4, 3],
  List<String> titles = const ['Last Last', 'Free Mind', 'Calm Down'],
}) {
  const artists = ['Burna Boy', 'Tems', 'Rema'];
  var day = 0;
  return buildRecap(
    year: 2026,
    plays: [
      for (var song = 0; song < plays.length; song++)
        for (var i = 0; i < plays[song]; i++)
          PlayRecord(
            songId: song + 1,
            atSec: DateTime(2026, 10, ++day, 23).millisecondsSinceEpoch ~/ 1000,
            msPlayed: 180000,
            completed: true,
          ),
    ],
    names: {
      for (var song = 0; song < plays.length; song++)
        song + 1: TrackName(title: titles[song], artist: artists[song]),
    },
  )!;
}

Finder _page(String id) => find.byKey(ValueKey('recap-$id'));

void main() {
  late FakePlayer player;
  late List<String> listener;
  late RecapSoundtrack soundtrack;

  setUp(() {
    player = FakePlayer();
    listener = [];
    soundtrack = RecapSoundtrack(
      player: player,
      resolve: (song) async => fakeSource(song.songId),
      takeOver: () async => listener.add('paused'),
      handBack: () async => listener.add('resumed'),
      fade: Duration.zero,
    );
  });

  /// Frames to start whatever was asked for, and one to finish it.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> open(
    WidgetTester tester, {
    Recap? recap,
    Size size = const Size(390, 844),
    bool reducedMotion = false,
    bool silent = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reducedMotion),
          child: RecapPage(
            recap: recap ?? _recap(),
            soundtrack: silent ? null : soundtrack,
          ),
        ),
      ),
    ));
    await settle(tester);
  }

  /// Taps the right-hand side, high enough to miss anything touchable.
  Future<void> next(WidgetTester tester) async {
    final size = tester.view.physicalSize;
    await tester.tapAt(Offset(size.width * 0.8, size.height * 0.2));
    await settle(tester);
  }

  Future<void> goTo(WidgetTester tester, String id) async {
    for (var i = 0; i < 12 && _page(id).evaluate().isEmpty; i++) {
      await next(tester);
    }
    expect(_page(id), findsOneWidget);
  }

  group('music', () {
    testWidgets('each page brings its own song', (tester) async {
      await open(tester);
      expect(player.loads, ['2']);
      expect(listener, ['paused']);

      await goTo(tester, 'top-song');
      expect(player.loads.last, '1');
    });

    testWidgets('the music button names the song and mutes it', (tester) async {
      await open(tester);
      expect(find.text('Free Mind'), findsOneWidget);

      await tester.tap(find.byTooltip('Mute music'));
      await settle(tester);
      expect(soundtrack.muted, isTrue);
      expect(_page('intro'), findsOneWidget);

      await tester.tap(find.byTooltip('Turn music on'));
      await settle(tester);
      expect(soundtrack.sounding, isTrue);
    });

    testWidgets('holding the page holds the music', (tester) async {
      await open(tester);

      final hold = await tester.startGesture(const Offset(300, 200));
      await tester.pump(const Duration(seconds: 1));
      expect(soundtrack.sounding, isFalse);

      await hold.up();
      await tester.pump();
      expect(soundtrack.sounding, isTrue);
      expect(_page('intro'), findsOneWidget);
    });

    testWidgets('leaving the app silences it', (tester) async {
      await open(tester);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(soundtrack.sounding, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(soundtrack.sounding, isTrue);
    });

    testWidgets('closing the recap hands your music back', (tester) async {
      await open(tester);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await settle(tester);

      expect(listener, ['paused', 'resumed']);
      expect(player.log.last, 'dispose');
    });

    testWidgets('without music there is no music or play button',
        (tester) async {
      await open(tester, silent: true, reducedMotion: true);
      expect(find.byTooltip('Mute music'), findsNothing);

      await goTo(tester, 'top-songs');
      expect(find.byTooltip('Play Calm Down'), findsNothing);
    });

    testWidgets('a play button on a song plays it', (tester) async {
      await open(tester, reducedMotion: true);
      await goTo(tester, 'top-songs');

      await tester.tap(find.byTooltip('Play Calm Down'));
      await settle(tester);

      expect(player.loads.last, '3');
      expect(_page('top-songs'), findsOneWidget);
    });
  });

  group('guessing the top song', () {
    testWidgets('waits for a guess, then says you were right', (tester) async {
      await open(tester);
      await goTo(tester, 'guess');

      await tester.pump(RecapPage.pageDuration * 2);
      expect(_page('guess'), findsOneWidget);
      expect(player.loads.last, isNot('1'));

      await tester.tap(find.byKey(const ValueKey('guess-1')));
      await settle(tester);

      expect(find.text('You know yourself.'), findsOneWidget);
      expect(_page('guess'), findsOneWidget);
      expect(player.loads.last, '1');

      // Answered, it moves along by itself again.
      await tester.pump(RecapPage.pageDuration);
      await settle(tester);
      expect(_page('top-song'), findsOneWidget);
    });

    testWidgets('a wrong guess is told the answer', (tester) async {
      await open(tester, reducedMotion: true);
      await goTo(tester, 'guess');

      await tester.tap(find.byKey(const ValueKey('guess-3')));
      await settle(tester);

      expect(find.text('It was Last Last.'), findsOneWidget);
    });

    testWidgets('a tie for first counts either one', (tester) async {
      await open(tester, recap: _recap(plays: [5, 5, 3]), reducedMotion: true);
      await goTo(tester, 'guess');

      await tester.tap(find.byKey(const ValueKey('guess-2')));
      await settle(tester);

      expect(find.text('You know yourself.'), findsOneWidget);
    });

    testWidgets('the first answer stands', (tester) async {
      await open(tester, reducedMotion: true);
      await goTo(tester, 'guess');

      await tester.tap(find.byKey(const ValueKey('guess-3')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('guess-1')));
      await settle(tester);

      expect(find.text('It was Last Last.'), findsOneWidget);
    });

    testWidgets('is left out with fewer than three songs', (tester) async {
      await open(tester, recap: _recap(plays: [8, 4]), reducedMotion: true);
      await next(tester);
      await next(tester);

      expect(_page('guess'), findsNothing);
      expect(_page('top-song'), findsOneWidget);
    });
  });

  testWidgets('pages sit in the middle of a wide screen', (tester) async {
    await open(tester, size: const Size(1280, 800), reducedMotion: true);

    final title = tester.getRect(find.text('Your 2026\nRecap'));
    expect(title.left, greaterThan(250));
  });

  testWidgets('dragging the record spins it without turning the page',
      (tester) async {
    await open(tester, reducedMotion: true);
    await goTo(tester, 'top-song');

    Matrix4 angle() => tester
        .widget<Transform>(find.byKey(const ValueKey('recap-record-disc')))
        .transform;
    final before = angle().clone();

    await tester.drag(
      find.byKey(const ValueKey('recap-record')),
      const Offset(90, 50),
    );
    await settle(tester);

    expect(angle(), isNot(before));
    expect(_page('top-song'), findsOneWidget);
  });

  testWidgets('sliding along the hours reads them out', (tester) async {
    await open(tester, reducedMotion: true);
    await goTo(tester, 'when');
    final bars = find.byKey(const ValueKey('recap-scrub-hours'));

    final rect = tester.getRect(bars);
    final finger = await tester.startGesture(rect.centerLeft + const Offset(2, 0));
    await finger.moveTo(rect.center);
    await tester.pump();
    expect(find.text('noon: 0 minutes'), findsOneWidget);

    await finger.moveTo(rect.centerRight - const Offset(2, 0));
    await tester.pump();
    expect(find.text('11 pm: 39 minutes'), findsOneWidget);

    await finger.up();
    await settle(tester);
    expect(_page('when'), findsOneWidget);
  });

  testWidgets('touching a week names it', (tester) async {
    await open(
      tester,
      recap: _recap(plays: [12, 10, 8]), // thirty days, five weeks
      reducedMotion: true,
    );
    await goTo(tester, 'time');

    final rect = tester.getRect(find.byKey(const ValueKey('recap-scrub-weeks')));
    await tester.tapAt(rect.centerLeft + const Offset(2, 0));
    await settle(tester);

    expect(find.text('Week of 1 Oct: 21 minutes'), findsOneWidget);
    expect(_page('time'), findsOneWidget);
  });

  const long = [
    'A very long song title that will need more than one line to be read',
    'Another title that goes on and on well past the edge of any screen',
    'Short',
  ];
  for (final size in const [Size(320, 568), Size(844, 390), Size(800, 1280)]) {
    testWidgets(
        'guessing fits ${size.width.toInt()}x${size.height.toInt()}, '
        'answered or not', (tester) async {
      await open(
        tester,
        recap: _recap(titles: long),
        size: size,
        reducedMotion: true,
      );
      await goTo(tester, 'guess');
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('guess-2')));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(_page('guess'), findsOneWidget);
    });
  }

  testWidgets('plays through with full motion', (tester) async {
    await open(tester);
    for (final id in const [
      'time',
      'guess',
      'top-song',
      'top-songs',
      'top-artist',
      'top-artists',
      'when',
      'habits',
      'summary',
    ]) {
      await goTo(tester, id);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 120));
      }
      expect(tester.takeException(), isNull, reason: id);
    }
  });
}
