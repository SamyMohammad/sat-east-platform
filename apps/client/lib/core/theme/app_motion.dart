import 'package:flutter/widgets.dart';
import 'package:flutter_animate/flutter_animate.dart';

abstract final class AppMotion {
  static const Duration press = Duration(milliseconds: 120);
  static const Duration state = Duration(milliseconds: 200);
  static const Duration enter = Duration(milliseconds: 320);
  static const Duration signature = Duration(milliseconds: 500);
  static const Duration stagger = Duration(milliseconds: 40);

  /// Rising curve drawing from 0 to its fraction, once (ADR-010).
  static const Duration curveDraw = Duration(milliseconds: 1100);

  /// Path rail filling to its fraction, once.
  static const Duration railFill = Duration(milliseconds: 900);

  /// Unlock Lottie, start to final frame, once.
  static const Duration celebration = Duration(milliseconds: 1800);

  static const Curve emphasized = Cubic(0.05, 0.7, 0.1, 1);
  static const Curve standard = Cubic(0.2, 0, 0, 1);

  /// The landing page curve, for the long one-shot draws.
  static const Curve decelerate = Cubic(0.16, 1, 0.3, 1);

  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  static Duration resolve(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;

  /// Adapter for `flutter_animate`: fades and lifts [child] in once. Under
  /// reduced motion it returns [child] untouched (the end state). Never
  /// repeats or loops.
  static Widget reveal(
    BuildContext context,
    Widget child, {
    Duration delay = Duration.zero,
    Duration duration = enter,
    Curve curve = emphasized,
  }) {
    if (reduced(context)) return child;
    return child
        .animate(delay: delay)
        .fadeIn(duration: duration, curve: curve)
        .slideY(begin: 0.04, end: 0, duration: duration, curve: curve);
  }

  /// Adapter for `fl_chart`: hand [ChartMotion.duration] and
  /// [ChartMotion.curve] to a chart. Zero duration under reduced motion, so
  /// the chart renders its end state.
  static ChartMotion chartMotion(BuildContext context) =>
      ChartMotion(duration: resolve(context, signature), curve: emphasized);
}

/// Duration and curve to hand to an `fl_chart` widget.
@immutable
class ChartMotion {
  const ChartMotion({required this.duration, required this.curve});

  final Duration duration;
  final Curve curve;
}
