import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/home/presentation/home_copy.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/shared/widgets/path_rail.dart';

const double _disc = 36;

/// The topic's steps on a rail that fills to the current [step], drawn on
/// the band.
class HomeStepper extends StatelessWidget {
  const HomeStepper({required this.step, super.key});
  final CurrentStep step;

  /// In `TopicStepKind` order, like [HomeCopy.stepNames].
  static const List<IconData> _icons = [
    AppIcons.video,
    AppIcons.notes,
    AppIcons.workedExample,
    AppIcons.homework,
    AppIcons.quiz,
  ];

  @override
  Widget build(BuildContext context) {
    final steps = step.total;
    final current = step.index;
    return Semantics(
      label: HomeCopy.step(
        current,
        steps,
        HomeCopy.stepNames[step.kind.index],
      ),
      child: ExcludeSemantics(
        child: Stack(
          children: [
            Positioned(
              top: _disc / 2 - AppSize.railWidth / 2,
              left: 0,
              right: 0,
              child: FractionallySizedBox(
                widthFactor: (steps - 1) / steps,
                child: PathRailLine(
                  axis: Axis.horizontal,
                  ground: PathRailGround.onBand,
                  fraction: steps > 1 ? (current - 1) / (steps - 1) : 0,
                ),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, kind) in step.steps.indexed.map(
                  (e) => (e.$1 + 1, e.$2),
                ))
                  Expanded(
                    child: _Step(
                      name: HomeCopy.stepNames[kind.index],
                      icon: _icons[kind.index],
                      state: i < current
                          ? _StepState.done
                          : i == current
                          ? _StepState.current
                          : _StepState.upcoming,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum _StepState { done, current, upcoming }

class _Step extends StatelessWidget {
  const _Step({required this.name, required this.icon, required this.state});
  final String name;
  final IconData icon;
  final _StepState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final (Color fill, Color ink, Color ring) = switch (state) {
      _StepState.done => (colors.bandAccent, colors.band, colors.bandAccent),
      _StepState.current => (colors.band, colors.bandAccent, colors.bandAccent),
      _StepState.upcoming => (
        colors.band,
        colors.bandInk2,
        colors.bandAccent.withValues(alpha: .28),
      ),
    };
    return Column(
      spacing: AppSpace.s2,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: fill,
            border: Border.all(color: ring, width: AppStroke.strong),
            boxShadow: state == _StepState.current
                ? [
                    BoxShadow(
                      color: colors.bandAccent.withValues(alpha: .12),
                      spreadRadius: AppSize.pathDiscHalo,
                    ),
                  ]
                : null,
          ),
          child: SizedBox.square(
            dimension: _disc,
            child: Icon(
              state == _StepState.done ? AppIcons.stepDone : icon,
              size: AppSize.iconStatus,
              color: ink,
            ),
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            name,
            maxLines: 1,
            // The rail needs equal columns, so the labels cap their scale.
            textScaler: MediaQuery.textScalerOf(
              context,
            ).clamp(maxScaleFactor: 1.2),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: state == _StepState.current
                  ? colors.bandInk
                  : colors.bandInk2,
            ),
          ),
        ),
      ],
    );
  }
}
