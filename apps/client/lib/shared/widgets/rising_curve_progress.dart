import 'package:flutter/widgets.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_motion.dart';
import 'package:sat_east_client/shared/widgets/painters/rising_curve_painter.dart';

/// Where a [RisingCurveProgress] sits, which picks its colours.
enum RisingCurveGround { onBand, onSurface }

/// Rising-curve progress meter: solid to [value], dashed after it, a dot at
/// [value]. Draws once from 0 and shows the end state under reduced motion.
/// Purely visual, so [semanticLabel] carries the meaning ("9 of 40 topics
/// passed") and the same text should appear beside it.
class RisingCurveProgress extends StatelessWidget {
  const RisingCurveProgress({
    required this.value,
    required this.semanticLabel,
    super.key,
    this.ground = RisingCurveGround.onSurface,
    this.height = 64,
  });

  /// Fraction of the curve that is solid, clamped to 0..1.
  final double value;
  final String semanticLabel;
  final RisingCurveGround ground;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final target = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    final onBand = ground == RisingCurveGround.onBand;
    final solid = onBand ? colors.bandAccent : colors.rail;
    final ghost = onBand
        ? colors.bandAccent.withValues(alpha: .22)
        : colors.lineStrong;
    final dotFill = onBand ? colors.band : colors.background;
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: target),
            duration: AppMotion.resolve(context, AppMotion.curveDraw),
            curve: AppMotion.decelerate,
            builder: (context, fraction, _) => CustomPaint(
              painter: RisingCurvePainter(
                fraction: fraction,
                solid: solid,
                ghost: ghost,
                dotFill: dotFill,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
