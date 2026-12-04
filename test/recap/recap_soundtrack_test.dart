/// The music behind the recap: which song, when it changes, and handing the
/// listener's own music back.
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:eq_app/data/play_history.dart';
import 'package:eq_app/services/recap/recap.dart';
import 'package:eq_app/services/recap/recap_soundtrack.dart';

import 'fake_preview_player.dart';

RecapSong _song(int id) =>
    RecapSong(songId: id, title: 'Song $id', artist: 'A');

void main() {
  late FakePlayer player;
  late List<String> listener;
  late Set<int> unplayable;
  Completer<void>? slow;

  setUp(() {
    player = FakePlayer();
    listener = [];
    unplayable = {};
    slow = null;
  });

  RecapSoundtrack soundtrack() => RecapSoundtrack(
        player: player,
        resolve: (song) async {
          if (song.songId == 99) await slow!.future;
          return unplayable.contains(song.songId) ? null : fakeSource(song.songId);
        },
        takeOver: () async => listener.add('paused'),
        handBack: () async => listener.add('resumed'),
        fade: Duration.zero,
      );

  test('pauses your music, then plays from a third of the way in', () async {
    final music = soundtrack();
    await music.play([_song(1)]);

    expect(listener, ['paused']);
    expect(player.log, ['load 1', 'seek 60', 'play']);
    expect(music.playing?.songId, 1);
  });

  test('the song already playing is left alone', () async {
    final music = soundtrack();
    await music.play([_song(1)]);
    player.log.clear();
    await music.play([_song(1), _song(2)]);

    expect(player.log, isEmpty);
    expect(listener, ['paused']);
  });

  test('a song that cannot be opened gives way to the next', () async {
    unplayable = {1};
    final music = soundtrack();
    await music.play([_song(1), _song(2)]);

    expect(music.playing?.songId, 2);
  });

  test('with nothing playable your music is never touched', () async {
    unplayable = {1, 2};
    final music = soundtrack();
    await music.play([_song(1), _song(2)]);
    await music.close();

    expect(listener, isEmpty);
    expect(player.log, ['dispose']);
  });

  test('the newest request wins over a slow one', () async {
    slow = Completer<void>();
    final music = soundtrack();
    final first = music.play([_song(99)]);
    await music.play([_song(2)]);
    slow!.complete();
    await first;

    expect(music.playing?.songId, 2);
    expect(player.log.where((e) => e.startsWith('load')), ['load 2']);
  });

  test('muting and holding each silence it until undone', () async {
    final music = soundtrack();
    await music.play([_song(1)]);
    player.log.clear();

    music.toggleMute();
    music.hold(true);
    music.toggleMute(); // still held
    music.hold(false);

    expect(player.log, ['pause', 'pause', 'pause', 'play']);
  });

  test('a song changed while muted stays silent', () async {
    final music = soundtrack();
    await music.play([_song(1)]);
    music.toggleMute();
    player.log.clear();
    await music.play([_song(2)]);

    expect(player.log, ['load 2', 'seek 60', 'pause']);
    expect(music.sounding, isFalse);
  });

  test('closing hands your music back', () async {
    final music = soundtrack();
    await music.play([_song(1)]);
    await music.close();

    expect(listener, ['paused', 'resumed']);
    expect(player.log.last, 'dispose');
  });

  test('if you start your own music, it steps aside and leaves it', () async {
    final music = soundtrack();
    await music.play([_song(1)]);
    player.log.clear();

    music.giveWay();
    await music.play([_song(2)]);
    await music.close();

    expect(listener, ['paused']);
    expect(player.log, ['pause', 'dispose']);
  });

  test('watches for your own music once it has taken over', () async {
    final own = StreamController<bool>.broadcast();
    final music = RecapSoundtrack(
      player: player,
      resolve: (song) async => fakeSource(song.songId),
      takeOver: () async => listener.add('paused'),
      handBack: () async => listener.add('resumed'),
      ownMusic: own.stream,
      fade: Duration.zero,
    );
    await music.play([_song(1)]);
    expect(music.available, isTrue);

    own.add(false);
    await Future<void>.delayed(Duration.zero);
    expect(music.available, isTrue);

    own.add(true);
    await Future<void>.delayed(Duration.zero);
    expect(music.available, isFalse);

    await music.close();
    expect(listener, ['paused']);
    expect(own.hasListener, isFalse);
  });

  test('a late report of the pause is not taken for your music', () async {
    final own = StreamController<bool>.broadcast();
    final music = RecapSoundtrack(
      player: player,
      resolve: (song) async => fakeSource(song.songId),
      takeOver: () async {},
      handBack: () async {},
      ownMusic: own.stream,
      fade: Duration.zero,
    );
    await music.play([_song(1)]);

    own.add(true); // still reporting what was true before the pause
    await Future<void>.delayed(Duration.zero);
    expect(music.gaveWay, isFalse);

    own.add(false);
    own.add(true);
    await Future<void>.delayed(Duration.zero);
    expect(music.gaveWay, isTrue);
  });

  test('a song that fails does not leave the last one silenced', () async {
    player.broken.add('2');
    final music = soundtrack();
    await music.play([_song(1)]);
    await music.play([_song(2), _song(1)]);

    // Song 1 was replaced by the attempt, so it has to be opened again.
    expect(player.loads, ['1', '2', '1']);
    expect(music.playing?.songId, 1);
  });

  test('with nothing left that opens, nothing is shown as playing', () async {
    player.broken.add('2');
    final music = soundtrack();
    await music.play([_song(1)]);
    var told = 0;
    music.addListener(() => told++);
    await music.play([_song(2)]);

    expect(music.available, isFalse);
    expect(told, 1);
  });

  test('closing while still taking over waits, then hands back', () async {
    final pausing = Completer<void>();
    final music = RecapSoundtrack(
      player: player,
      resolve: (song) async => fakeSource(song.songId),
      takeOver: () async {
        await pausing.future;
        listener.add('paused');
      },
      handBack: () async => listener.add('resumed'),
      fade: Duration.zero,
    );
    final started = music.play([_song(1)]);
    await Future<void>.delayed(Duration.zero);
    final closing = music.close();
    pausing.complete();
    await started;
    await closing;

    expect(listener, ['paused', 'resumed']);
    expect(player.log, ['dispose']);
  });

  group('which songs suit each page', () {
    final recap = buildRecap(
      year: 2026,
      plays: [
        for (var i = 0; i < 12; i++)
          PlayRecord(
            songId: i < 5
                ? 1
                : i < 9
                    ? 2
                    : 3,
            atSec: DateTime(2026, 10, i + 1).millisecondsSinceEpoch ~/ 1000,
            msPlayed: 180000,
            completed: true,
          ),
      ],
      names: const {
        1: TrackName(title: 'One', artist: 'Rema'),
        2: TrackName(title: 'Two', artist: 'Tems'),
        3: TrackName(title: 'Three', artist: 'Tems'),
      },
    )!;

    List<int> ids(String page) =>
        [for (final s in songsFor(page, recap)) s.songId];

    test('the top song page leads with the top song', () {
      expect(ids('top-song').first, 1);
      expect(ids('summary').first, 1);
    });

    test('the build-up saves the top song for its reveal', () {
      expect(ids('intro').first, 2);
    });

    test('the artist pages lead with a song by the top artist', () {
      expect(recap.topArtists.first.name, 'Tems');
      expect(ids('top-artist').first, 2);
    });

    test('every page can fall back to the rest, each song once', () {
      expect(ids('intro'), [2, 1, 3]);
    });

    test('the guessing page does not give the answer away', () {
      // Nothing beyond the three choices here, so one of the others.
      expect(ids('guess').first, 2);
    });
  });
}
