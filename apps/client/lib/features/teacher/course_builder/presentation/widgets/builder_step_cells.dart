import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/topic_readiness.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/course_builder_readiness_copy.dart';

/// One step of the locked path: a check when ready, a "4/10" pill when short,
/// solid when it blocks students.
class BuilderStepCell extends StatelessWidget {
  const BuilderStepCell({
    required this.readiness,
    required this.step,
    super.key,
  });
  final TopicReadiness readiness;
  final TopicStep step;

  @override
  Widget build(BuildContext context) {
    final scheme = context.appColors;
    final level = readiness.level(step);
    final text = stepCellText(readiness, step);
    final visual = switch (level) {
      StepLevel.ready => DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.correctWash,
          shape: BoxShape.circle,
        ),
        child: SizedBox.square(
          dimension: AppSpace.s6,
          child: Icon(
            AppIcons.stepDone,
            size: AppSize.iconStatus - AppSpace.s1,
            color: scheme.correct,
          ),
        ),
      ),
      StepLevel.belowTarget => _pill(
        text,
        foreground: scheme.warmInk,
        background: scheme.warm,
        border: scheme.warmLine,
      ),
      StepLevel.blocksStudents => _pill(
        text,
        foreground: scheme.onBrand,
        background: scheme.warning,
        border: scheme.warning,
      ),
    };
    return SizedBox(
      width: AppSize.builderStepCell,
      child: Semantics(
        label: stepLevelLabel(step, level),
        child: ExcludeSemantics(child: Center(child: visual)),
      ),
    );
  }

  Widget _pill(
    String text, {
    required Color foreground,
    required Color background,
    required Color border,
  }) => DecoratedBox(
    decoration: BoxDecoration(
      color: background,
      border: Border.all(color: border),
      borderRadius: BorderRadius.circular(AppRadius.control),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s2,
        vertical: AppSpace.s1,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, style: AppType.count.copyWith(color: foreground)),
      ),
    ),
  );
}

/// "3 of 5 steps ready", with a "Blocks students" marker, for trees too
/// narrow for five cells.
class BuilderStepMeter extends StatelessWidget {
  const BuilderStepMeter({required this.readiness, super.key});
  final TopicReadiness readiness;

  @override
  Widget build(BuildContext context) {
    final scheme = context.appColors;
    final style = Theme.of(context).textTheme.bodySmall;
    final blocks = readiness.blockingSteps.isNotEmpty;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpace.s2,
      children: [
        Text(
          stepsReadyText(readiness),
          style: style?.copyWith(color: scheme.inkSecondary),
        ),
        if (blocks)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpace.s1,
            children: [
              Icon(
                AppIcons.error,
                size: AppSize.iconStatus - AppSpace.s1,
                color: scheme.warning,
              ),
              Flexible(
                child: Text(
                  'Blocks students',
                  style: style?.copyWith(
                    color: scheme.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
