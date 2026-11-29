import 'package:flutter/material.dart';
import 'package:sat_east_client/shared/widgets/painters/tiled_watermark_painter.dart';

/// Faint diagonal repeat of [text] over its parent. Taps pass through.
class TiledWatermark extends StatelessWidget {
  const TiledWatermark({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    // onSurface keeps the mark readable on both light and dark surfaces.
    final theme = Theme.of(context);
    final style = (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.1),
      fontWeight: FontWeight.w600,
    );
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: TiledWatermarkPainter(text: text, style: style),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}
