import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/skills/domain/entities/skills_overview.dart';
import 'package:sat_east_client/features/skills/presentation/skills_copy.dart';

/// Page head: Domine title, then (once loaded) where the numbers come from
/// and how many questions are solved.
class SkillsHead extends StatelessWidget {
  const SkillsHead({required this.wide, this.summary, super.key});

  /// Desktop title size and spacing.
  final bool wide;

  /// Null while loading, empty or failed: the title stands alone.
  final SkillsSummary? summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final summary = this.summary;
    final secondary = theme.textTheme.bodyMedium?.copyWith(
      color: colors.inkSecondary,
    );
    return Padding(
      padding: wide
          ? const EdgeInsets.only(top: AppSpace.s12, bottom: AppSpace.s6)
          : const EdgeInsets.only(top: AppSpace.s6, bottom: AppSpace.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              SkillsCopy.title,
              style: (wide ? AppType.pageTitleDesktop : AppType.pageTitle)
                  .copyWith(color: colors.ink),
            ),
          ),
          if (summary != null) ...[
            const SizedBox(height: AppSpace.s2),
            Text(
              SkillsCopy.headSubtitle(summary.gradedAnswers),
              style: secondary,
            ),
            Text(
              SkillsCopy.solved(summary.solved, summary.total),
              style: secondary,
            ),
          ],
        ],
      ),
    );
  }
}
