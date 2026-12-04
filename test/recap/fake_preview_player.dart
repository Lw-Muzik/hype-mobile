/// A preview player that notes what it was asked to do.
library;

import 'package:just_audio/just_audio.dart';

import 'package:eq_app/services/recap/recap_soundtrack.dart';

class FakePlayer implements PreviewPlayer {
  final log = <String>[];

  /// Ids that fail to open.
  final broken = <String>{};

  /// The ids opened, oldest first.
  List<String> get loads => [
        for (final entry in log)
          if (entry.startsWith('load ')) entry.substring(5),
      ];

  @override
  Future<Duration?> load(AudioSource source) async {
    final id = (source as UriAudioSource).uri.pathSegments.last;
    log.add('load $id');
    if (broken.contains(id)) throw Exception('cannot open $id');
    return const Duration(seconds: 200);
  }

  @override
  Future<void> seek(Duration position) async =>
      log.add('seek ${position.inSeconds}');

  @override
  void play() => log.add('play');

  @override
  Future<void> pause() async => log.add('pause');

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> dispose() async => log.add('dispose');
}

AudioSource fakeSource(int id) => AudioSource.uri(Uri.parse('file:///$id'));
