import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Repeats [text] diagonally over the whole canvas, static and faint.
class TiledWatermarkPainter extends CustomPainter {
  TiledWatermarkPainter({required this.text, required this.style})
    : _painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();

  final String text;
  final TextStyle style;
  final TextPainter _painter;

  static const double _angle = -math.pi / 6;
  static const double _gapX = 72;
  static const double _gapY = 88;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || text.isEmpty) return;
    canvas
      ..clipRect(Offset.zero & size)
      ..rotate(_angle);
    // Rotating shifts the visible area; cover its bounding box.
    final reach = size.width + size.height;
    final stepX = _painter.width + _gapX;
    final stepY = _painter.height + _gapY;
    var row = 0;
    for (var y = -reach * 0.2; y < reach; y += stepY, row++) {
      final shift = row.isEven ? 0.0 : stepX / 2;
      for (var x = -reach * 0.6 - shift; x < reach; x += stepX) {
        _painter.paint(canvas, Offset(x, y));
      }
    }
  }

  @override
  bool shouldRepaint(TiledWatermarkPainter oldDelegate) =>
      oldDelegate.text != text || oldDelegate.style != style;
}
