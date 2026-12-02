import 'package:flutter/widgets.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/shared/widgets/painters/band_painter.dart';

/// Navy band ground with a graph-paper grid and a soft glow (DESIGN.md, Band
/// surface). Only for the Home hero and the quiz-pass moment (ADR-010).
/// Descendant text and icons default to `bandInk`.
class BandSurface extends StatelessWidget {
  const BandSurface({required this.child, super.key, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final inset = padding;
    return DefaultTextStyle.merge(
      style: TextStyle(color: colors.bandInk),
      child: IconTheme.merge(
        data: IconThemeData(color: colors.bandInk),
        child: ClipRect(
          child: RepaintBoundary(
            child: ColoredBox(
              color: colors.band,
              child: CustomPaint(
                painter: BandPainter(
                  grid: colors.bandGrid,
                  glow: colors.bandGlow,
                ),
                child: inset == null
                    ? child
                    : Padding(padding: inset, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
