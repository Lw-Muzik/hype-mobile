/// The parts of the recap you can touch: the guessing game, the record, the
/// bars and the play buttons.
library;

import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../services/recap/recap.dart';
import '../../services/recap/recap_soundtrack.dart';
import '../../themes/ember.dart';
import '../../widgets/artwork_widget.dart';
import 'recap_bars.dart';
import 'recap_motion.dart';

/// What the page tells the things on it.
class RecapScope extends InheritedWidget {
  const RecapScope({
    super.key,
    required this.soundtrack,
    required this.guessed,
    required this.onGuess,
    required this.onPlay,
    required super.child,
  });

  /// Null when the recap has no music.
  final RecapSoundtrack? soundtrack;

  /// The song picked on the guessing page, once one has been.
  final int? guessed;
  final ValueChanged<int> onGuess;
  final ValueChanged<RecapSong> onPlay;

  static RecapScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RecapScope>()!;

  @override
  bool updateShouldNotify(RecapScope old) =>
      old.guessed != guessed || old.soundtrack != soundtrack;
}

/// A song's cover, or a note where it has none.
class RecapArtwork extends StatelessWidget {
  const RecapArtwork({
    super.key,
    required this.song,
    required this.side,
    this.radius = Ember.radiusCard,
  });

  final RecapSong song;
  final double side;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: side,
      height: side,
      color: Ember.ground,
      child: Icon(
        Icons.music_note_rounded,
        size: side * 0.4,
        color: Ember.accent,
      ),
    );
    final Widget art;
    final url = song.artworkUrl;
    final path = song.path;
    if (url != null) {
      art = CachedNetworkImage(
        imageUrl: url,
        width: side,
        height: side,
        fit: BoxFit.cover,
        errorWidget: (_, _, _) => fallback,
      );
    } else if (path != null) {
      art = ArtworkWidget(
        songId: song.songId,
        path: path,
        width: side,
        height: side,
        borderRadius: BorderRadius.zero,
      );
    } else {
      art = fallback;
    }
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: art);
  }
}

/// Plays [song]. Dances while it is the one playing.
class PlaySongButton extends StatelessWidget {
  const PlaySongButton({super.key, required this.song, required this.color});

  final RecapSong song;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scope = RecapScope.of(context);
    final soundtrack = scope.soundtrack;
    if (soundtrack == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: soundtrack,
      builder: (context, _) {
        if (soundtrack.gaveWay) return const SizedBox.shrink();
        final dancing = soundtrack.sounding &&
            soundtrack.playing?.songId == song.songId;
        return IconButton(
          tooltip: 'Play ${song.title}',
          color: color,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 44, height: 44),
          onPressed: () => scope.onPlay(song),
          icon: dancing
              ? MiniEqualiser(color: color, dancing: true, size: 22)
              : const Icon(Icons.play_circle_fill_rounded, size: 32),
        );
      },
    );
  }
}

/// Three of the listener's songs: which did they play most?
class GuessSong extends StatelessWidget {
  const GuessSong({super.key, required this.recap, required this.width});

  /// Needs at least three songs.
  final Recap recap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final scope = RecapScope.of(context);
    final top = recap.topSongs;
    final most = top.first.plays;
    // Mixed up, but the same way every time it is shown.
    final mixed = [top[1], top[0], top[2]];
    final turn = recap.plays % 3;
    final options = [...mixed.sublist(turn), ...mixed.sublist(0, turn)];

    final guessed = scope.guessed;
    // A tie for first has more than one right answer.
    final right = top.any((s) => s.songId == guessed && s.plays == most);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (index, song) in options.indexed)
          RecapEnter(
            order: index + 1,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _Pressable(
                key: ValueKey('guess-${song.songId}'),
                onTap: () => guessed == null
                    ? scope.onGuess(song.songId)
                    : scope.onPlay(song),
                child: _GuessOption(
                  song: song,
                  width: width,
                  answered: guessed != null,
                  correct: song.plays == most,
                  picked: song.songId == guessed,
                ),
              ),
            ),
          ),
        SizedBox(
          width: width,
          height: 60,
          child: Align(
            alignment: Alignment.centerLeft,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(
                guessed == null
                    ? 'Take a guess.'
                    : right
                        ? 'You know yourself.'
                        : 'It was ${top.first.title}.',
                key: ValueKey(guessed),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Ember.textPrimary,
                  fontSize: 19,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _GuessOption extends StatelessWidget {
  const _GuessOption({
    required this.song,
    required this.width,
    required this.answered,
    required this.correct,
    required this.picked,
  });

  final RecapSong song;
  final double width;
  final bool answered;
  final bool correct;
  final bool picked;

  @override
  Widget build(BuildContext context) {
    final won = answered && correct;
    final missed = answered && picked && !correct;
    final ink = won ? Ember.ground : Ember.textPrimary;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: answered && !correct && !picked ? 0.4 : 1,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: width,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: won
              ? Ember.accent
              : Ember.textPrimary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            width: 2,
            color: missed ? Ember.textPrimary : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            RecapArtwork(song: song, side: 52, radius: 10),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    // The count is the answer, so it waits for the guess.
                    answered
                        ? '${song.plays} ${song.plays == 1 ? 'play' : 'plays'}'
                        : song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: ink.withValues(alpha: 0.7),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            if (won || missed)
              Icon(
                won ? Icons.check_circle_rounded : Icons.cancel_rounded,
                color: ink,
              ),
          ],
        ),
      ),
    );
  }
}

/// Shrinks under the finger.
class _Pressable extends StatefulWidget {
  const _Pressable({super.key, required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  void _set(bool down) => setState(() => _down = down);

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _set(true),
          onTapUp: (_) => _set(false),
          onTapCancel: () => _set(false),
          onTap: widget.onTap,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 90),
            scale: _down ? 0.96 : 1,
            child: widget.child,
          ),
        ),
      );
}

/// A record with [label] in the middle. It turns while there is music, and a
/// finger can spin it either way.
class SpinningRecord extends StatefulWidget {
  const SpinningRecord({super.key, required this.label, this.size = 260});

  final Widget label;
  final double size;

  @override
  State<SpinningRecord> createState() => _SpinningRecordState();
}

class _SpinningRecordState extends State<SpinningRecord>
    with SingleTickerProviderStateMixin {
  /// 33⅓ turns a minute, in radians a second.
  static const _playing = 2 * pi * (100 / 3) / 60;
  static const _fastest = 25.0;

  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double _angle = 0;
  double _speed = 0;
  double _clicked = 0;
  Offset? _finger;
  RecapSoundtrack? _soundtrack;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _soundtrack = RecapScope.of(context).soundtrack;
    if (MediaQuery.disableAnimationsOf(context)) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) {
    final seconds = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (_finger != null) return;
    final target = _soundtrack?.sounding ?? true ? _playing : 0.0;
    // Eases back to its own speed after a spin.
    _speed += (target - _speed) * min(1, seconds * 2);
    setState(() => _angle += _speed * seconds);
  }

  Offset _fromCentre(Offset local) =>
      local - Offset(widget.size / 2, widget.size / 2);

  void _grab(Offset local) => _finger = _fromCentre(local);

  void _turn(Offset local) {
    final from = _finger;
    final to = _fromCentre(local);
    _finger = to;
    if (from == null) return;
    var delta = to.direction - from.direction;
    // The short way round.
    if (delta > pi) delta -= 2 * pi;
    if (delta < -pi) delta += 2 * pi;
    _clicked += delta.abs();
    if (_clicked > pi / 6) {
      _clicked = 0;
      HapticFeedback.selectionClick();
    }
    setState(() => _angle += delta);
  }

  void _letGo(DragEndDetails details) {
    final at = _finger;
    _finger = null;
    if (at == null || at.distanceSquared < 1) return;
    final velocity = details.velocity.pixelsPerSecond;
    final turning =
        (at.dx * velocity.dy - at.dy * velocity.dx) / at.distanceSquared;
    _speed = turning.clamp(-_fastest, _fastest);
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    // Drags only, so a tap still turns the page.
    return GestureDetector(
      key: const ValueKey('recap-record'),
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (d) => _grab(d.localPosition),
      onHorizontalDragUpdate: (d) => _turn(d.localPosition),
      onHorizontalDragEnd: _letGo,
      onHorizontalDragCancel: () => _finger = null,
      onVerticalDragStart: (d) => _grab(d.localPosition),
      onVerticalDragUpdate: (d) => _turn(d.localPosition),
      onVerticalDragEnd: _letGo,
      onVerticalDragCancel: () => _finger = null,
      child: SizedBox.square(
        dimension: size,
        // Turning every frame; the rest of the page need not be redrawn.
        child: RepaintBoundary(
          child: Transform.rotate(
            key: const ValueKey('recap-record-disc'),
            angle: _angle,
            child: CustomPaint(
              painter: const _DiscPainter(),
              child: Center(
                child: SizedBox.square(
                  dimension: size * 0.56,
                  child: ClipOval(child: FittedBox(child: widget.label)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscPainter extends CustomPainter {
  const _DiscPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.width / 2;
    canvas.drawCircle(centre, radius, Paint()..color = Ember.ground);
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < 9; i++) {
      groove.color = Ember.textPrimary.withValues(alpha: i.isEven ? 0.12 : 0.06);
      canvas.drawCircle(centre, radius * (0.6 + i * 0.043), groove);
    }
    // Two streaks of light on the grooves, which show it turning.
    final shine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = radius * 0.2
      ..color = Ember.textPrimary.withValues(alpha: 0.1);
    for (final start in const [-0.5, pi - 0.5]) {
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: radius * 0.78),
        start,
        0.7,
        false,
        shine,
      );
    }
    canvas.drawCircle(
      centre + Offset(0, -radius * 0.9),
      radius * 0.035,
      Paint()..color = Ember.accent,
    );
  }

  @override
  bool shouldRepaint(_DiscPainter old) => false;
}

/// Bars a finger can run along, reading each one out.
class ScrubBars extends StatefulWidget {
  const ScrubBars({
    super.key,
    required this.barsKey,
    required this.values,
    required this.width,
    required this.height,
    required this.color,
    required this.pickedColor,
    required this.textColor,
    required this.hint,
    required this.labelFor,
    this.highlight,
    this.rise = 1,
    this.axis,
  });

  final Key barsKey;
  final List<int> values;
  final double width;
  final double height;
  final Color color;
  final Color pickedColor;
  final Color textColor;

  /// What is said before any bar is picked.
  final String hint;
  final String Function(int index) labelFor;

  /// The bar picked out until a finger picks another.
  final int? highlight;
  final double rise;

  /// Names under the bars.
  final Widget? axis;

  @override
  State<ScrubBars> createState() => _ScrubBarsState();
}

class _ScrubBarsState extends State<ScrubBars> {
  int? _picked;

  void _pick(Offset local) {
    final count = widget.values.length;
    final index =
        (local.dx / widget.width * count).floor().clamp(0, count - 1);
    if (index == _picked) return;
    HapticFeedback.selectionClick();
    setState(() => _picked = index);
  }

  @override
  Widget build(BuildContext context) {
    final picked = _picked;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          key: widget.barsKey,
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _pick(d.localPosition),
          // Claims the tap, so touching a bar does not turn the page.
          onTapUp: (_) {},
          onHorizontalDragStart: (d) => _pick(d.localPosition),
          onHorizontalDragUpdate: (d) => _pick(d.localPosition),
          child: SizedBox(
            width: widget.width,
            height: widget.height,
            child: RecapBars(
              values: widget.values,
              color: widget.color,
              highlight: picked ?? widget.highlight,
              highlightColor: widget.pickedColor,
              rise: widget.rise,
            ),
          ),
        ),
        if (widget.axis != null) ...[const SizedBox(height: 8), widget.axis!],
        const SizedBox(height: 10),
        SizedBox(
          width: widget.width,
          child: Text(
            picked == null ? widget.hint : widget.labelFor(picked),
            style: TextStyle(
              color: widget.textColor,
              fontSize: picked == null ? 13 : 18,
              height: 1.3,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
