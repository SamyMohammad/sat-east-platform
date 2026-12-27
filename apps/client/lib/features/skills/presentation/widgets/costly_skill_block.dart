import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/skills/domain/entities/skills_overview.dart';
import 'package:sat_east_client/features/skills/presentation/skills_copy.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/skills_section.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The skill that costs the most answers, under a 2px ink rule, with a way
/// to practise it when the server named a topic for it, or else a link to
/// practise [weakest].
class CostlySkillBlock extends StatelessWidget {
  const CostlySkillBlock({
    required this.skill,
    required this.topicId,
    required this.routeForPractice,
    this.weakest,
    super.key,
  });

  final SkillMastery skill;

  /// Where to practise [skill]; no button when null.
  final String? topicId;
  final String Function(String topicId) routeForPractice;

  /// The weakest skill, offered as a link when [topicId] is null so the
  /// block still leads to practice; ignored while [topicId] is set.
  final WeakSkill? weakest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final topicId = this.topicId;
    final weakest = topicId == null ? this.weakest : null;
    return SkillsSection(
      rule: SkillsSectionRule.strong,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.s3,
        children: [
          Semantics(
            header: true,
            child: Text(
              skill.name,
              style: AppType.section.copyWith(color: colors.ink),
              textDirection: TextDirection.ltr,
            ),
          ),
          Text.rich(
            TextSpan(
              text: SkillsCopy.costlyLead,
              children: [
                TextSpan(
                  text: SkillsCopy.missedOf(skill.misses, skill.attempts),
                  style: TextStyle(
                    color: colors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const TextSpan(text: '.'),
              ],
            ),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.inkSecondary,
            ),
          ),
          if (topicId != null)
            LoadingButton(
              label: SkillsCopy.practiseSkill,
              icon: AppIcons.forward,
              onPressed: () => context.go(routeForPractice(topicId)),
            ),
          if (weakest != null)
            LoadingButton(
              key: const ValueKey('skills-costly-weakest'),
              label: SkillsCopy.practiseNamed(weakest.name),
              icon: AppIcons.forward,
              variant: AppButtonVariant.tertiary,
              onPressed: () => context.go(routeForPractice(weakest.topicId)),
            ),
        ],
      ),
    );
  }
}
