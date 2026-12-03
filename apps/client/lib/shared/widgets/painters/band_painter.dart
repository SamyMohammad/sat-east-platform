import 'package:flutter/widgets.dart';

import 'package:sat_east_client/core/theme/app_tokens.dart';

/// Graph-paper grid and soft radial glow of the navy band (approved mock).
/// Without a [glow] it paints the grid alone (the tint grid on page heads).
///
/// The grid is 1px lines every [AppSize.bandGrid] px, offset by -1px so the
/// first line sits on the edge. The glow is a [AppSize.bandGlow] px circle
/// whose centre is [AppSize.bandGlowInset] px in from the right edge and
/// 20px down.
class BandPainter extends CustomPainter {
  const BandPainter({required this.grid, this.glow});

  final Color grid;
  final Color? glow;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = AppStroke.thin
      ..style = PaintingStyle.stroke;
    const half = AppStroke.thin / 2;
    for (var x = -AppStroke.thin; x < size.width; x += AppSize.bandGrid) {
      canvas.drawLine(
        Offset(x + half, 0),
        Offset(x + half, size.height),
        gridPaint,
      );
    }
    for (var y = -AppStroke.thin; y < size.height; y += AppSize.bandGrid) {
      canvas.drawLine(
        Offset(0, y + half),
        Offset(size.width, y + half),
        gridPaint,
      );
    }
    final glow = this.glow;
    if (glow == null) return;
    const radius = AppSize.bandGlow / 2;
    final center = Offset(size.width - AppSize.bandGlowInset, 20);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [glow, glow.withAlpha(0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(BandPainter oldDelegate) =>
      oldDelegate.grid != grid || oldDelegate.glow != glow;
}
