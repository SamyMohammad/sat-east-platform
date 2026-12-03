import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/skills/domain/entities/skills_overview.dart';
import 'package:sat_east_client/features/skills/presentation/skills_copy.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/mastery_band_chip.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/skill_sparkline.dart';

/// One skill in "All skills": name and Domine score ("–" while the band is
/// thin: too few answers to rate, whatever mastery the server sends), then
/// the band icon and word, accuracy and speed, and the weekly sparkline with
/// its change once there are two weeks of history.
class SkillRow extends StatelessWidget {
  const SkillRow({required this.skill, super.key});

  final SkillMastery skill;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final mastery = skill.band == MasteryBand.thin ? null : skill.mastery;
    final stats = SkillsCopy.accuracyLine(skill);
    final delta = skill.history.spanDelta;
    return Semantics(
      container: true,
      label: [
        skill.name,
        if (mastery != null) '${SkillsCopy.mastery(mastery)} of 100',
        SkillsCopy.band(skill.band),
        ?stats,
        if (delta != null)
          SkillsCopy.sparkDeltaSpoken(
            delta,
            since: skill.history.first.weekStart,
          ),
      ].join(', '),
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.line)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.s3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.s1,
              children: [
                Row(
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
                    Text(
                      mastery == null ? '–' : SkillsCopy.mastery(mastery),
                      style: AppType.numeralRow.copyWith(
                        color: mastery == null
                            ? colors.inkTertiary
                            : colors.ink,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: AppSpace.s3,
                  runSpacing: AppSpace.s1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    MasteryBandStatus(skill.band),
                    if (stats != null)
                      Text(
                        stats,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.inkSecondary,
                        ),
                      ),
                    if (delta != null) SkillTrendMini(history: skill.history),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
