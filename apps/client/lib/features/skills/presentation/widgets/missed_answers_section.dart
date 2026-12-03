import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/skills/domain/entities/skills_overview.dart';
import 'package:sat_east_client/features/skills/presentation/skills_copy.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/mastery_band_chip.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/skills_section.dart';
import 'package:sat_east_client/shared/widgets/growing_bar.dart';

/// Skills that lost answers, most misses first: name, count, a bar relative
/// to the most misses, and the band icon and word.
class MissedAnswersSection extends StatelessWidget {
  const MissedAnswersSection({required this.skills, super.key});

  /// Every skill; the section keeps only those with misses.
  final List<SkillMastery> skills;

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
              share: skills.missShare(skill),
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
    required this.share,
    required this.index,
    super.key,
  });

  final SkillMastery skill;
  final double share;
  final int index;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Semantics(
      container: true,
      label: SkillsCopy.missedSpoken(skill),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.s2,
          children: [
            Row(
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
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  spacing: AppSpace.s1,
                  children: [
                    Text(
                      '${skill.misses}',
                      style: AppType.numeralRow.copyWith(color: colors.ink),
                    ),
                    Text(
                      SkillsCopy.missedUnit,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            GrowingBar(
              value: share,
              color: skill.band.missBar(colors),
              index: index,
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: MasteryBandStatus(skill.band),
            ),
          ],
        ),
      ),
    );
  }
}
