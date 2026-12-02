import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:sat_east_client/core/theme/app_tokens.dart';

/// The landing hero rising curve as a progress meter.
///
/// Solid up to [fraction] of the curve length, dashed after it, and a dot at
/// [fraction]. Control points follow the approved mock.
class RisingCurvePainter extends CustomPainter {
  const RisingCurvePainter({
    required this.fraction,
    required this.solid,
    required this.ghost,
    required this.dotFill,
  });

  final double fraction;
  final Color solid;
  final Color ghost;
  final Color dotFill;

  static const double _inset = 4;
  static const double _topInset = 6;
  static const double _dotRadius = 5;
  static const double _dash = 3;
  static const double _gap = 6;

  /// The full curve inside [size].
  static Path curve(Size size) {
    final w = size.width;
    final h = size.height;
    return Path()
      ..moveTo(_inset, h - _topInset)
      ..cubicTo(w * .35, h - _topInset, w * .45, h * .55, w * .62, h * .32)
      ..cubicTo(w * .79, h * .09, w * .86, h * .1, w - _inset, _topInset);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final metric = curve(size).computeMetrics().first;
    final cut = metric.length * fraction.clamp(0.0, 1.0);
    final ghostPaint = Paint()
      ..color = ghost
      ..style = PaintingStyle.stroke
      ..strokeWidth = AppStroke.strong
      ..strokeCap = StrokeCap.round;
    for (var d = cut; d < metric.length; d += _dash + _gap) {
      canvas.drawPath(
        metric.extractPath(d, math.min(d + _dash, metric.length)),
        ghostPaint,
      );
    }
    final solidPaint = Paint()
      ..color = solid
      ..style = PaintingStyle.stroke
      ..strokeWidth = AppStroke.curve
      ..strokeCap = StrokeCap.round;
    if (cut > 0) canvas.drawPath(metric.extractPath(0, cut), solidPaint);
    final tangent = metric.getTangentForOffset(cut);
    if (tangent == null) return;
    canvas
      ..drawCircle(tangent.position, _dotRadius, Paint()..color = dotFill)
      ..drawCircle(
        tangent.position,
        _dotRadius,
        Paint()
          ..color = solid
          ..style = PaintingStyle.stroke
          ..strokeWidth = AppStroke.current,
      );
  }

  @override
  bool shouldRepaint(RisingCurvePainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.solid != solid ||
      oldDelegate.ghost != ghost ||
      oldDelegate.dotFill != dotFill;
}
