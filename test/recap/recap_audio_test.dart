/// Where the recap's songs come from, and giving the listener their music back.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';

import 'package:eq_app/data/streamed_track.dart';
import 'package:eq_app/services/recap/recap.dart';
import 'package:eq_app/services/recap/recap_audio.dart';

RecapSong _song(int id, {String? path}) =>
    RecapSong(songId: id, title: 'Song $id', artist: 'A', path: path);

void main() {
  late Directory dir;
  late List<String> asked;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('recap');
    asked = [];
  });

  tearDown(() => dir.deleteSync(recursive: true));

  File file(String name) => File('${dir.path}/$name')..writeAsStringSync('x');

  Future<Uri?> sourceFor(
    RecapSong song, {
    File? cached,
    bool mayStream = true,
  }) async {
    final source = await recapSource(
      song,
      cached: (_) => cached,
      streamed: () async => const [
        StreamedTrack(
          videoId: 'abc',
          songId: 7,
          title: 'Song 7',
          lastPlayedSec: 0,
        ),
      ],
      streamUrl: (videoId) async {
        asked.add(videoId);
        return 'https://example.com/$videoId';
      },
      mayStream: () => mayStream,
    );
    return (source as UriAudioSource?)?.uri;
  }

  test('a file on this device is played from the device', () async {
    final local = file('one.mp3');

    expect(
      await sourceFor(_song(1, path: local.path)),
      Uri.file(local.path),
    );
    expect(asked, isEmpty);
  });

  test('a file that has gone is skipped', () async {
    expect(await sourceFor(_song(1, path: '${dir.path}/gone.mp3')), isNull);
  });

  test('a cloud song already saved plays from the saved copy', () async {
    final saved = file('saved.audio');
    final uri = await sourceFor(
      _song(2, path: 'https://drive.example.com/2'),
      cached: saved,
    );

    expect(uri, Uri.file(saved.path));
  });

  test('a cloud song not saved is skipped', () async {
    expect(
      await sourceFor(_song(2, path: 'https://drive.example.com/2')),
      isNull,
    );
  });

  test('a streamed song is looked up afresh', () async {
    expect(
      await sourceFor(_song(7)),
      Uri.parse('https://example.com/abc'),
    );
    expect(asked, ['abc']);
  });

  test('nothing is streamed when your data setting says no', () async {
    expect(await sourceFor(_song(7), mayStream: false), isNull);
    expect(asked, isEmpty);
  });

  group('your own music', () {
    late List<String> did;

    setUp(() => did = []);

    ListenerHandover handover({
      required bool playing,
      bool granted = true,
    }) =>
        ListenerHandover(
          isPlaying: () => playing,
          pause: () async => did.add('pause'),
          play: () async => did.add('play'),
          askFocus: () async => granted,
        );

    test('is paused, then started again', () async {
      final yours = handover(playing: true);
      await yours.takeOver();
      await yours.handBack();

      expect(did, ['pause', 'play']);
    });

    test('is not started if it was not playing', () async {
      final yours = handover(playing: false);
      await yours.takeOver();
      await yours.handBack();

      expect(did, isEmpty);
    });

    test('without the sound system\'s leave the recap stays silent', () async {
      final yours = handover(playing: false, granted: false);

      await expectLater(yours.takeOver(), throwsStateError);
    });
  });
}
