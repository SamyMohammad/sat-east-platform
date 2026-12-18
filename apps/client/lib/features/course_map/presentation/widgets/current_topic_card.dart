import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/course_map/presentation/course_map_copy.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';
import 'package:sat_east_client/shared/widgets/step_segments.dart';

/// The inline card under the current topic: a mini step bar, the step line
/// and Continue. Without a [step] (the topic could not be read) it shows
/// Continue alone.
class CurrentTopicCard extends StatelessWidget {
  const CurrentTopicCard({
    required this.topicId,
    required this.topicTitle,
    required this.step,
    super.key,
  });

  final String topicId;
  final String topicTitle;
  final CurrentStep? step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final step = this.step;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.brandWash,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (step != null) ...[
              StepSegments(
                done: step.index,
                total: CurrentStep.total,
              ),
              const SizedBox(height: AppSpace.s3),
            ],
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.s3,
              runSpacing: AppSpace.s3,
              children: [
                if (step != null)
                  Text(
                    CourseMapCopy.stepLine(step),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colors.ink,
                    ),
                  ),
                LoadingButton(
                  label: CourseMapCopy.continueButton,
                  icon: AppIcons.forward,
                  onPressed: () =>
                      context.go(AppRoutes.topic(topicId), extra: topicTitle),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
