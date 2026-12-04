/// The recap, one full screen at a time.
///
/// Tap to go on, tap the left edge to go back, hold to stay. Pages turn by
/// themselves unless the system asks for less motion, and each brings one of
/// the listener's own songs with it.
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../Helpers/Channel.dart';
import '../../services/recap/recap.dart';
import '../../services/recap/recap_soundtrack.dart';
import '../../themes/ember.dart';
import 'recap_motion.dart';
import 'recap_play.dart';
import 'recap_stories.dart';

/// Writes the picture to the cache and hands it to the system share sheet.
Future<bool> shareRecapImage(Uint8List png) async {
  final dir = Directory('${(await getTemporaryDirectory()).path}/recap');
  await dir.create(recursive: true);
  final file = File('${dir.path}/hype-recap.png');
  await file.writeAsBytes(png, flush: true);
  return Channel.shareImage(file.path);
}

class RecapPage extends StatefulWidget {
  const RecapPage({
    super.key,
    required this.recap,
    this.share,
    this.soundtrack,
  });

  /// How long a page stays before turning.
  static const pageDuration = Duration(seconds: 7);

  final Recap recap;

  /// Takes the summary as a PNG; false when it could not be shared.
  final Future<bool> Function(Uint8List png)? share;

  /// The music, closed along with the page. Without it the recap is silent.
  final RecapSoundtrack? soundtrack;

  @override
  State<RecapPage> createState() => _RecapPageState();
}

class _RecapPageState extends State<RecapPage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  /// The height of the progress bar and the buttons under it.
  static const _chrome = 59.0;

  late final List<RecapStory> _stories = recapStories(widget.recap);
  late final AnimationController _time =
      AnimationController(vsync: this, duration: RecapPage.pageDuration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _go(_index + 1);
        });

  /// The circle that brings a page in over the one before.
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 1,
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed && _previous != null) {
        setState(() => _previous = null);
      }
    });

  final _cardKey = GlobalKey();
  int _index = 0;

  /// The page being covered, while the next one arrives.
  RecapStory? _previous;
  Offset? _origin;
  int? _guessed;

  /// Which burst of confetti is showing; none when zero.
  int _burst = 0;
  int _bursts = 0;
  bool _still = false;
  bool _sharing = false;

  bool get _isLast => _index == _stories.length - 1;

  bool get _awaitingGuess =>
      _stories[_index].id == 'guess' && _guessed == null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _playFor(_stories.first.id);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    // So the mark is in the shared picture even if it is taken at once.
    precacheImage(const AssetImage('assets/mark.png'), context);
    _resume();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    widget.soundtrack?.hold(state != AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _time.dispose();
    _reveal.dispose();
    unawaited(widget.soundtrack?.close());
    super.dispose();
  }

  void _resume() {
    // The guessing page waits for its answer.
    if (_still || _isLast || _awaitingGuess) {
      _time.stop();
    } else {
      _time.forward();
    }
  }

  void _playFor(String id) {
    // Once guessed, the guessing page may as well play the answer.
    final page = id == 'guess' && _guessed != null ? 'top-song' : id;
    unawaited(widget.soundtrack?.play(songsFor(page, widget.recap)));
  }

  void _go(int index, {Offset? from}) {
    if (index < 0 || index >= _stories.length) return;
    final id = _stories[index].id;
    final celebrate = !_still && (id == 'top-song' || id == 'summary');
    setState(() {
      _previous = _still ? null : _stories[_index];
      _origin = from;
      _index = index;
      _burst = celebrate ? ++_bursts : 0;
    });
    if (!_still) _reveal.forward(from: 0);
    HapticFeedback.selectionClick();
    _time.value = 0;
    _resume();
    _playFor(id);
  }

  void _guess(int songId) {
    if (_guessed != null) return;
    final top = widget.recap.topSongs;
    final right = top.any(
      (s) => s.songId == songId && s.plays == top.first.plays,
    );
    setState(() {
      _guessed = songId;
      if (right && !_still) _burst = ++_bursts;
    });
    HapticFeedback.mediumImpact();
    _time.value = 0;
    _resume();
    _playFor('guess');
  }

  /// A song asked for by name.
  void _play(RecapSong song) {
    final soundtrack = widget.soundtrack;
    if (soundtrack == null) return;
    if (soundtrack.muted) soundtrack.toggleMute();
    unawaited(soundtrack.play([song]));
    // Time to hear it before the page turns.
    _time.value = 0;
    _resume();
  }

  Future<void> _share() async {
    if (_sharing) return;
    // Drawing a picture this large takes a moment on a slower phone.
    setState(() => _sharing = true);
    final messenger = ScaffoldMessenger.of(context);
    var shared = false;
    try {
      final boundary =
          _cardKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      // Redrawn at full size, so it does not matter how small the screen
      // shows it.
      final image = await boundary.toImage(pixelRatio: kSharePixelRatio);
      final ByteData? data;
      try {
        data = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      shared = await (widget.share ?? shareRecapImage)(
        data!.buffer.asUint8List(),
      );
    } catch (e) {
      debugPrint('Recap not shared: $e');
    }
    if (!mounted) return;
    setState(() => _sharing = false);
    if (!shared) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't share your recap. Try again.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final story = _stories[_index];
    final dark = ThemeData.estimateBrightnessForColor(story.ground) ==
        Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: story.ground,
        body: RecapScope(
          soundtrack: widget.soundtrack,
          guessed: _guessed,
          onGuess: _guess,
          onPlay: _play,
          child: Listener(
            onPointerDown: (_) => _time.stop(),
            onPointerUp: (_) => _resume(),
            onPointerCancel: (_) => _resume(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (tap) {
                final width = MediaQuery.sizeOf(context).width;
                _go(
                  tap.globalPosition.dx < width / 3 ? _index - 1 : _index + 1,
                  from: tap.localPosition,
                );
              },
              // Claims a long press, so letting go does not turn the page.
              onLongPressStart: (_) => widget.soundtrack?.hold(true),
              onLongPressEnd: (_) => widget.soundtrack?.hold(false),
              onLongPressCancel: () => widget.soundtrack?.hold(false),
              onHorizontalDragEnd: (drag) {
                final velocity = drag.primaryVelocity ?? 0;
                if (velocity.abs() < 200) return;
                _go(velocity < 0 ? _index + 1 : _index - 1);
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_previous case final previous?)
                    _layer(previous, top: false),
                  _layer(story, top: true),
                  if (_burst > 0)
                    RecapConfetti(
                      key: ValueKey(_burst),
                      colors: [
                        for (final color in const [
                          Ember.accent,
                          Color(0xFF04B706),
                          Ember.textPrimary,
                          Color(0xFF241B45),
                        ])
                          if (color != story.ground) color,
                      ],
                    ),
                  Align(
                    alignment: Alignment.topCenter,
                    child: SafeArea(
                      bottom: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [_progress(story.ink), _controls(story.ink)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// One page, ground and all, so it can be laid over another.
  Widget _layer(RecapStory story, {required bool top}) => KeyedSubtree(
        key: ValueKey('recap-${story.id}'),
        child: IgnorePointer(
          ignoring: !top,
          child: AnimatedBuilder(
            animation: _reveal,
            builder: (context, child) => ClipPath(
              clipper: RecapReveal(
                origin: _origin,
                progress: top ? _reveal.value : 1,
              ),
              child: child,
            ),
            child: ColoredBox(
              color: story.ground,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _backdrop(story),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.only(top: _chrome),
                      child: story.id == 'summary'
                          ? _summary(story)
                          : _poster(story),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _backdrop(RecapStory story) {
    Widget paint(bool lively) => RecapBackdrop(
          motif: story.motif,
          color: story.ink,
          lively: lively,
        );
    final soundtrack = widget.soundtrack;
    if (soundtrack == null) return paint(false);
    return ListenableBuilder(
      listenable: soundtrack,
      builder: (context, _) => paint(soundtrack.sounding),
    );
  }

  /// What is playing, with a mute button, and the way out.
  Widget _controls(Color ink) {
    final soundtrack = widget.soundtrack;
    return Row(
      children: [
        Expanded(
          child: soundtrack == null
              ? const SizedBox()
              : ListenableBuilder(
                  listenable: soundtrack,
                  builder: (context, _) => !soundtrack.available
                      ? const SizedBox(height: 48)
                      : Row(
                          children: [
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: soundtrack.muted
                                  ? 'Turn music on'
                                  : 'Mute music',
                              color: ink,
                              onPressed: soundtrack.toggleMute,
                              icon: soundtrack.muted
                                  ? const Icon(Icons.volume_off_rounded)
                                  : MiniEqualiser(
                                      color: ink,
                                      dancing: soundtrack.sounding,
                                    ),
                            ),
                            Expanded(
                              child: Text(
                                soundtrack.playing!.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
        ),
        IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          color: ink,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }

  Widget _progress(Color ink) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(
          children: [
            for (var i = 0; i < _stories.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: AnimatedBuilder(
                    animation: _time,
                    builder: (context, _) => LinearProgressIndicator(
                      minHeight: 3,
                      value: i < _index || (i == _index && (_still || _isLast))
                          ? 1
                          : i == _index
                              ? _time.value
                              : 0,
                      color: ink,
                      backgroundColor: ink.withValues(alpha: 0.25),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

  /// The page's bars rise as it arrives.
  Widget _rising(RecapStory story) => TweenAnimationBuilder<double>(
        key: ValueKey(story.id),
        tween: Tween(begin: _still ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, rise, _) => story.build(rise),
      );

  Widget _poster(RecapStory story) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: LayoutBuilder(
          builder: (context, space) => SizedBox.expand(
            child: FittedBox(
              fit: BoxFit.contain,
              // Against the corner on an upright phone; in the middle where
              // there is width to spare.
              alignment: space.maxWidth > space.maxHeight
                  ? Alignment.bottomCenter
                  : Alignment.bottomLeft,
              child: SizedBox(width: kStoryWidth, child: _rising(story)),
            ),
          ),
        ),
      );

  Widget _summary(RecapStory story) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          children: [
            Expanded(
              child: SizedBox.expand(
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: RepaintBoundary(
                      key: _cardKey,
                      child: story.build(1),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: story.ink,
                foregroundColor: story.ground,
                minimumSize: const Size(200, 48),
              ),
              onPressed: _share,
              icon: _sharing
                  ? SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: story.ground,
                      ),
                    )
                  : const Icon(Icons.ios_share_rounded, size: 20),
              label: const Text('Share'),
            ),
          ],
        ),
      );
}
