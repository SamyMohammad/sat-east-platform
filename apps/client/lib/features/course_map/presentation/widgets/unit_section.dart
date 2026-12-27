import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/course_map/presentation/course_map_copy.dart';
import 'package:sat_east_client/features/course_map/presentation/course_map_marks.dart';
import 'package:sat_east_client/features/course_map/presentation/widgets/topic_row.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/shared/widgets/path_rail.dart';

/// A unit: its heading, "X of Y topics passed" and its topics on a path rail
/// that fills to the unit's passed share.
class UnitSection extends StatelessWidget {
  const UnitSection({
    required this.unit,
    required this.continueTopic,
    required this.step,
    required this.justUnlocked,
    required this.onUnlockComplete,
    super.key,
    this.accessApp,
    this.currentCardKey,
  });

  final MapUnit unit;
  final ContinueTopic? continueTopic;
  final CurrentStep? step;
  final Set<String> justUnlocked;
  final VoidCallback onUnlockComplete;
  final bool? accessApp;
  final Key? currentCardKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    const railInset = AppSize.pathDisc / 2;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s8, bottom: AppSpace.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (unit.title case final title?) ...[
            Semantics(
              header: true,
              child: Text(
                title,
                style: AppType.section.copyWith(color: colors.ink),
                textDirection: TextDirection.ltr,
              ),
            ),
            const SizedBox(height: AppSpace.s1),
            Text(
              CourseMapCopy.progress(unit.passedCount, unit.topics.length),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.inkSecondary,
              ),
            ),
            const SizedBox(height: AppSpace.s4),
          ],
          Stack(
            children: [
              if (unit.topics.length > 1)
                PositionedDirectional(
                  start: railInset - AppSize.railWidth / 2,
                  top: topicRowTop + railInset,
                  bottom: railInset,
                  child: PathRailLine(fraction: railFraction(unit)),
                ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final topic in unit.topics)
                    TopicRow(
                      key: ValueKey(topic.id),
                      topic: topic,
                      mark: topicMarkOf(topic, continueTopic),
                      step: step,
                      currentCardKey: currentCardKey,
                      justUnlocked: justUnlocked.contains(topic.id),
                      onUnlockComplete: onUnlockComplete,
                      accessApp: accessApp,
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
