import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/skills/domain/entities/skills_overview.dart';
import 'package:sat_east_client/features/skills/presentation/skills_copy.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/mastery_band_chip.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/skill_topic_link.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/skills_section.dart';
import 'package:sat_east_client/shared/widgets/growing_bar.dart';

/// Skills with misses, ordered by count and charted by share of attempts.
class MissedAnswersSection extends StatelessWidget {
  const MissedAnswersSection({
    required this.skills,
    required this.topicForSkill,
    super.key,
  });

  /// Every skill; the section keeps only those with misses.
  final List<SkillMastery> skills;
  final String? Function(String code) topicForSkill;

  @override
  Widget build(BuildContext context) {
    final missed = skills.byMisses;
    if (missed.isEmpty) return const SizedBox.shrink();
    return SkillsSection(
      rule: SkillsSectionRule.none,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s4,
        children: [
          const SkillsSectionTitle(SkillsCopy.missedTitle),
          for (final (index, skill) in missed.indexed)
            _MissedRow(
              key: ValueKey('missed-${skill.code}'),
              skill: skill,
              topicId: topicForSkill(skill.code),
              index: index,
            ),
        ],
      ),
    );
  }
}

class _MissedRow extends StatelessWidget {
  const _MissedRow({
    required this.skill,
    required this.topicId,
    required this.index,
    super.key,
  });

  final SkillMastery skill;
  final String? topicId;
  final int index;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return SkillTopicLink(
      topicId: topicId,
      label: SkillsCopy.missedSpoken(skill),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s2,
        children: [
          // The ratio takes its own width (at most half the row, for large
          // text) and the name takes the rest.
          LayoutBuilder(
            builder: (context, constraints) => Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              spacing: AppSpace.s3,
              children: [
                Expanded(
                  child: Text(
                    skill.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.ink,
                      fontWeight: FontWeight.w500,
                    ),
                    textDirection: TextDirection.ltr,
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth / 2,
                  ),
                  child: Text(
                    SkillsCopy.missRatio(skill.misses, skill.attempts),
                    style: AppType.numeralRow.copyWith(color: colors.ink),
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ),
          GrowingBar(
            value: skill.missShare,
            color: skill.band.missBar(colors),
            index: index,
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: MasteryBandStatus(skill.band),
          ),
        ],
      ),
    );
  }
}
