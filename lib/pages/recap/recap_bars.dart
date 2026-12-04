/// The recap's one recurring shape: listening drawn the way an equaliser draws
/// sound. Every bar is a real figure (an hour of the day, or a week).
library;

import 'package:flutter/material.dart';

class RecapBars extends StatelessWidget {
  const RecapBars({
    super.key,
    required this.values,
    required this.color,
    this.highlight,
    this.highlightColor,
    this.rise = 1,
  });

  final List<int> values;
  final Color color;

  /// The bar to pick out, drawn in [highlightColor].
  final int? highlight;
  final Color? highlightColor;

  /// 0 flat, 1 full height.
  final double rise;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.infinite,
        painter: _BarsPainter(this),
      );
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.bars);

  final RecapBars bars;

  @override
  void paint(Canvas canvas, Size size) {
    final values = bars.values;
    if (values.isEmpty) return;
    final top = values.reduce((a, b) => a > b ? a : b);
    final slot = size.width / values.length;
    final width = slot * 0.68;
    // A quiet hour still shows as a stub, so the scale reads as a whole day.
    final stub = width < 4 ? width : 4.0;
    for (var i = 0; i < values.length; i++) {
      final share = top == 0 ? 0.0 : values[i] / top;
      final height = stub + (size.height - stub) * share * bars.rise;
      final paint = Paint()
        ..color = i == bars.highlight
            ? bars.highlightColor ?? bars.color
            : bars.color;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * slot + (slot - width) / 2, size.height - height,
              width, height),
          const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.bars.rise != bars.rise ||
      old.bars.values != bars.values ||
      old.bars.color != bars.color ||
      old.bars.highlight != bars.highlight;
}
