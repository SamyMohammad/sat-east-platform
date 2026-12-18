import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/builder_topic.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/topic_readiness.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/course_builder_readiness_copy.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/builder_status.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/builder_step_cells.dart';

/// A topic in the tree: grip, number and title, five step cells (or the text
/// meter when [meter]), status and the ⋮ [menu].
class BuilderTopicRow extends StatelessWidget {
  const BuilderTopicRow({
    required this.topic,
    required this.code,
    required this.selected,
    required this.meter,
    required this.handle,
    required this.menu,
    required this.onOpen,
    super.key,
  });
  final BuilderTopic topic;
  final String code;
  final bool selected;

  /// Show the "3 of 5 steps ready" meter instead of five cells.
  final bool meter;
  final Widget handle;
  final Widget menu;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = context.appColors;
    final theme = Theme.of(context);
    final readiness = topic.readiness;
    final meta = <Widget>[
      Text(
        pluralize(topic.subtopicCount, 'subtopic'),
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.inkTertiary,
        ),
      ),
      if (topic.isFreePreview) const _FreePreviewTag(),
      if (meter && readiness != null) BuilderStepMeter(readiness: readiness),
      if (meter) BuilderStatus(isPublished: topic.isPublished),
    ];
    return Material(
      color: selected ? scheme.brandWash : Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Row(
        children: [
          handle,
          Expanded(
            child: InkWell(
              key: ValueKey('topic-${topic.id}'),
              onTap: onOpen,
              borderRadius: BorderRadius.circular(AppRadius.control),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.s2),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: AppSpace.s1,
                        children: [
                          Row(
                            spacing: AppSpace.s2,
                            children: [
                              Text(
                                code,
                                style: AppType.count.copyWith(
                                  color: scheme.inkTertiary,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  topic.title,
                                  textDirection: TextDirection.ltr,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: AppSpace.s2,
                            runSpacing: AppSpace.s1,
                            children: meta,
                          ),
                        ],
                      ),
                    ),
                    if (!meter) ...[
                      if (readiness == null)
                        SizedBox(
                          width:
                              AppSize.builderStepCell * TopicStep.values.length,
                        )
                      else
                        for (final step in TopicStep.values)
                          BuilderStepCell(readiness: readiness, step: step),
                      SizedBox(
                        width: AppSize.builderStatus,
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: BuilderStatus(
                              isPublished: topic.isPublished,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          menu,
        ],
      ),
    );
  }
}

class _FreePreviewTag extends StatelessWidget {
  const _FreePreviewTag();
  @override
  Widget build(BuildContext context) {
    final scheme = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.correctWash,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s2),
        child: Text(
          'Free preview',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: scheme.correct,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
