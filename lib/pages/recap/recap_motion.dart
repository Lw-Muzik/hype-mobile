/// The recap's movement. All of it is left out when the system asks for less
/// motion.
library;

import 'dart:math';

import 'package:flutter/material.dart';

/// Springs [child] up into place, later for a higher [order].
class RecapEnter extends StatelessWidget {
  const RecapEnter({super.key, required this.order, required this.child});

  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final delay = order * 110;
    final total = delay + 520;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutBack),
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 40),
          child: child,
        ),
      ),
    );
  }
}

/// What turns behind a page.
enum RecapMotif { rings, rays, columns }

/// Large, faint shapes at the top of a page, where its words are not. They
/// move harder while music is playing ([lively]).
class RecapBackdrop extends StatefulWidget {
  const RecapBackdrop({
    super.key,
    required this.motif,
    required this.color,
    required this.lively,
  });

  final RecapMotif motif;
  final Color color;
  final bool lively;

  @override
  State<RecapBackdrop> createState() => _RecapBackdropState();
}

class _RecapBackdropState extends State<RecapBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _BackdropPainter(
              _loop,
              widget.motif,
              widget.color,
              widget.lively,
            ),
          ),
        ),
      );
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.loop, this.motif, this.color, this.lively)
      : super(repaint: loop);

  final Animation<double> loop;
  final RecapMotif motif;
  final Color color;
  final bool lively;

  @override
  void paint(Canvas canvas, Size size) {
    // Whole turns per loop, so it joins up with itself.
    final turn = loop.value * 2 * pi;
    // Two beats a second while there is music, a slow breath when not.
    final beat = lively ? pow(sin(turn * 8).abs(), 3).toDouble() : 0.0;
    final side = size.shortestSide;
    switch (motif) {
      case RecapMotif.rings:
        final centre = Offset(size.width * 0.82, size.height * 0.2);
        for (var i = 0; i < 6; i++) {
          final radius = side * (0.12 + i * 0.13) * (1 + beat * 0.04);
          final paint = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = side * 0.028
            ..strokeCap = StrokeCap.round
            ..color = color.withValues(alpha: 0.16 - i * 0.018);
          final start = turn * (i.isEven ? 1 : -1) + i;
          canvas.drawArc(
            Rect.fromCircle(center: centre, radius: radius),
            start,
            pi * 1.4,
            false,
            paint,
          );
        }
      case RecapMotif.rays:
        final centre = Offset(size.width * 0.5, size.height * 0.28);
        final reach = size.longestSide;
        final paint = Paint()
          ..color = color.withValues(alpha: 0.09 + beat * 0.05);
        const rays = 14;
        for (var i = 0; i < rays; i++) {
          final angle = turn / 2 + i * 2 * pi / rays;
          canvas.drawPath(
            Path()
              ..moveTo(centre.dx, centre.dy)
              ..arcTo(
                Rect.fromCircle(center: centre, radius: reach),
                angle,
                pi / rays,
                false,
              )
              ..close(),
            paint,
          );
        }
      case RecapMotif.columns:
        const columns = 18;
        final slot = size.width / columns;
        final paint = Paint()..color = color.withValues(alpha: 0.13);
        for (var i = 0; i < columns; i++) {
          // Two waves out of step, so neighbours never move together.
          final wave = (sin(turn * (lively ? 9 : 2) + i * 1.7) +
                      sin(turn * (lively ? 5 : 1) + i * 0.6)) /
                  4 +
              0.5;
          final height = size.height * (0.05 + wave * (lively ? 0.26 : 0.1));
          canvas.drawRRect(
            RRect.fromRectAndCorners(
              Rect.fromLTWH(i * slot + slot * 0.18, 0, slot * 0.64, height),
              bottomLeft: Radius.circular(slot * 0.32),
              bottomRight: Radius.circular(slot * 0.32),
            ),
            paint,
          );
        }
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter old) =>
      old.motif != motif || old.color != color || old.lively != lively;
}

/// One burst of paper from near the top of the page.
class RecapConfetti extends StatefulWidget {
  const RecapConfetti({super.key, required this.colors});

  final List<Color> colors;

  @override
  State<RecapConfetti> createState() => _RecapConfettiState();
}

class _RecapConfettiState extends State<RecapConfetti>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fall = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..forward();

  @override
  void dispose() {
    _fall.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(
          size: Size.infinite,
          painter: _ConfettiPainter(_fall, widget.colors),
        ),
      );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.fall, this.colors) : super(repaint: fall);

  final Animation<double> fall;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final t = fall.value;
    if (t >= 1) return;
    // Seeded, so every frame throws the same pieces.
    final random = Random(7);
    final from = Offset(size.width / 2, size.height * 0.3);
    final unit = size.shortestSide;
    final fade = t < 0.7 ? 1.0 : (1 - t) / 0.3;
    for (var i = 0; i < 90; i++) {
      final angle = random.nextDouble() * 2 * pi;
      final speed = (0.25 + random.nextDouble() * 0.95) * unit;
      final spin = (random.nextDouble() - 0.5) * 22;
      final thrown = Curves.easeOutCubic.transform(t);
      final at = from +
          Offset(cos(angle), sin(angle) - 0.35) * speed * thrown +
          Offset(0, size.height * 0.55 * t * t);
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(spin * t);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: unit * 0.022,
          height: unit * 0.012,
        ),
        Paint()..color = colors[i % colors.length].withValues(alpha: fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.colors != colors;
}

/// A circle growing from [origin] until it covers everything: how one page
/// gives way to the next.
class RecapReveal extends CustomClipper<Path> {
  const RecapReveal({required this.origin, required this.progress});

  /// Where it grows from; the middle of the right edge when null.
  final Offset? origin;
  final double progress;

  @override
  Path getClip(Size size) {
    if (progress >= 1) return Path()..addRect(Offset.zero & size);
    final from = origin ?? Offset(size.width, size.height / 2);
    final furthest = Offset(
      max(from.dx, size.width - from.dx),
      max(from.dy, size.height - from.dy),
    ).distance;
    return Path()
      ..addOval(Rect.fromCircle(
        center: from,
        radius: furthest * Curves.easeInOutCubic.transform(progress),
      ));
  }

  @override
  bool shouldReclip(RecapReveal old) =>
      old.progress != progress || old.origin != origin;
}

/// Four bars that dance while [dancing].
class MiniEqualiser extends StatefulWidget {
  const MiniEqualiser({
    super.key,
    required this.color,
    required this.dancing,
    this.size = 18,
  });

  final Color color;
  final bool dancing;
  final double size;

  @override
  State<MiniEqualiser> createState() => _MiniEqualiserState();
}

class _MiniEqualiserState extends State<MiniEqualiser>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(MiniEqualiser old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    if (!widget.dancing || MediaQuery.disableAnimationsOf(context)) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(widget.size),
        painter: _EqualiserPainter(_loop, widget.color),
      );
}

class _EqualiserPainter extends CustomPainter {
  _EqualiserPainter(this.loop, this.color) : super(repaint: loop);

  final Animation<double> loop;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final turn = loop.value * 2 * pi;
    final slot = size.width / 4;
    final paint = Paint()..color = color;
    for (var i = 0; i < 4; i++) {
      final height = size.height * (0.35 + 0.6 * sin(turn + i * 1.9).abs());
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
              i * slot + slot * 0.15, size.height - height, slot * 0.7, height),
          const Radius.circular(1),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_EqualiserPainter old) => old.color != color;
}
