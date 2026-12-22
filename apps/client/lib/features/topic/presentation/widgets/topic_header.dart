import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/shared/widgets/step_segments.dart';

/// The topic's title, then "Topic 1.1 · 2 of 5 steps done" and one segment
/// per step. The summary wraps below the title at narrow widths or large text.
class TopicHeader extends StatelessWidget {
  const TopicHeader({
    required this.sortLabel,
    required this.title,
    required this.done,
    required this.total,
    super.key,
  });

  final String sortLabel;
  final String title;
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final wide = MediaQuery.sizeOf(context).width >= AppSize.pageHeadSplit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: (wide ? AppType.pageTitleDesktop : AppType.pageTitle)
                .copyWith(
                  color: colors.ink,
                ),
            textDirection: TextDirection.ltr,
          ),
        ),
        const SizedBox(height: AppSpace.s1),
        Text(
          total > 0
              ? TopicCopy.stepsSummary(sortLabel, done, total)
              : TopicCopy.topicLabel(sortLabel),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.inkSecondary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (total > 0) ...[
          const SizedBox(height: AppSpace.s3),
          StepSegments(done: done, total: total),
        ],
      ],
    );
  }
}
