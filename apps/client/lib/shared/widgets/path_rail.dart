import 'package:flutter/widgets.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_motion.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';

/// State of a topic disc on the path rail.
enum PathDiscState { passed, current, open, locked }

/// A 40px topic disc on the path rail (the landing method path).
///
/// Passed is a navy disc with a Baby Blue ring and the [label]; current is a
/// ground disc with a `rail` ring and a soft outer ring; locked is a surface
/// disc with the lock icon; open is the current disc without the soft outer
/// ring (an open topic that is not the one to continue). Status is never
/// colour alone: the caller shows the status word beside the disc, as the
/// course map row does.
class PathRailDisc extends StatelessWidget {
  const PathRailDisc({required this.state, required this.label, super.key});

  final PathDiscState state;

  /// Topic number such as "1.2". Not shown when locked (a lock icon is).
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final (
      Color fill,
      Color ink,
      Color ring,
      double ringWidth,
    ) = switch (state) {
      PathDiscState.passed => (
        colors.band,
        colors.bandAccent,
        colors.bandAccent,
        AppStroke.strong,
      ),
      PathDiscState.current || PathDiscState.open => (
        colors.background,
        colors.ink,
        colors.rail,
        AppStroke.strong,
      ),
      PathDiscState.locked => (
        colors.surface,
        colors.inkTertiary,
        colors.lineStrong,
        AppStroke.thin,
      ),
    };
    return SizedBox.square(
      dimension: AppSize.pathDisc,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: fill,
          border: Border.all(color: ring, width: ringWidth),
          boxShadow: state == PathDiscState.current
              ? [
                  BoxShadow(
                    color: colors.rail.withValues(alpha: .18),
                    spreadRadius: AppSize.pathDiscHalo,
                  ),
                ]
              : null,
        ),
        child: Center(
          child: state == PathDiscState.locked
              ? Icon(AppIcons.locked, size: AppSize.iconStatus, color: ink)
              // The disc is a fixed size; large text scales the number
              // down to fit instead of spilling over the ring.
              : Padding(
                  padding: const EdgeInsets.all(AppSpace.s1),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      textDirection: TextDirection.ltr,
                      style: AppType.discLabel.copyWith(color: ink),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Where a [PathRailLine] sits, which picks its colours.
enum PathRailGround { onBand, onSurface }

/// The 2px rail between discs. Fills to [fraction] once from the start and
/// shows the end state under reduced motion. Needs a bounded length along
/// [axis] (put it in a `Positioned`, `Expanded` or `SizedBox`).
class PathRailLine extends StatelessWidget {
  const PathRailLine({
    required this.fraction,
    super.key,
    this.axis = Axis.vertical,
    this.ground = PathRailGround.onSurface,
  });

  final double fraction;
  final Axis axis;
  final PathRailGround ground;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final onBand = ground == PathRailGround.onBand;
    final track = onBand
        ? colors.bandAccent.withValues(alpha: .18)
        : colors.line;
    final fill = onBand ? colors.bandAccent : colors.rail;
    final target = fraction.isFinite ? fraction.clamp(0.0, 1.0) : 0.0;
    final vertical = axis == Axis.vertical;
    return ExcludeSemantics(
      child: SizedBox(
        width: vertical ? AppSize.railWidth : null,
        height: vertical ? null : AppSize.railWidth,
        child: ColoredBox(
          color: track,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: target),
            duration: AppMotion.resolve(context, AppMotion.railFill),
            curve: AppMotion.decelerate,
            builder: (context, value, _) => Align(
              alignment: vertical
                  ? AlignmentDirectional.topCenter
                  : AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                key: const ValueKey('path-rail-fill'),
                widthFactor: vertical ? 1 : value,
                heightFactor: vertical ? value : 1,
                child: ColoredBox(color: fill),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
