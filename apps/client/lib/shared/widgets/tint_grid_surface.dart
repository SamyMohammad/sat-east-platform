import 'package:flutter/widgets.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/shared/widgets/painters/band_painter.dart';

/// The faint `tintGrid` graph paper behind a page head (DESIGN.md, Band
/// surface; course map and skills only). Texture only: it never carries
/// content and adds no colour of its own.
class TintGridSurface extends StatelessWidget {
  const TintGridSurface({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: BandPainter(grid: context.appColors.tintGrid),
      child: child,
    ),
  );
}
