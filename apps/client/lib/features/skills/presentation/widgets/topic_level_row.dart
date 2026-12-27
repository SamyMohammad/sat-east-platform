import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/skills/domain/entities/skills_overview.dart';
import 'package:sat_east_client/features/skills/presentation/skills_copy.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/mastery_band_chip.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/skill_topic_link.dart';

/// One topic: title, "X of Y solved" and its level icon and word.
class TopicLevelRow extends StatelessWidget {
  const TopicLevelRow({required this.topic, super.key, this.locked = false});

  final TopicLevel topic;

  /// No link; the spoken label says so.
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final solved = SkillsCopy.topicSolved(topic.solved, topic.total);
    return SkillTopicLink(
      topicId: locked ? null : topic.topicId,
      title: topic.title,
      label: [
        topic.title,
        solved,
        SkillsCopy.band(topic.level),
        if (locked) SkillsCopy.locked,
      ].join(', '),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.line)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s3),
          child: Row(
            spacing: AppSpace.s3,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      topic.title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.ink,
                        fontWeight: FontWeight.w500,
                      ),
                      textDirection: TextDirection.ltr,
                    ),
                    Text(
                      solved,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: MasteryBandStatus(topic.level),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
