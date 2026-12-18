import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/shared/widgets/step_segments.dart';

/// Topic number, title, and how many of its steps are done.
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          TopicCopy.eyebrow(sortLabel),
          style: theme.textTheme.labelLarge?.copyWith(
            color: colors.brand,
            fontWeight: FontWeight.w600,
          ),
          textDirection: TextDirection.ltr,
        ),
        const SizedBox(height: AppSpace.s1),
        Semantics(
          header: true,
          child: Text(
            title,
            style: AppType.pageTitle.copyWith(color: colors.ink),
            textDirection: TextDirection.ltr,
          ),
        ),
        if (total > 0) ...[
          const SizedBox(height: AppSpace.s4),
          StepSegments(done: done, total: total),
          const SizedBox(height: AppSpace.s2),
          Text(
            TopicCopy.stepsDone(done, total),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.inkSecondary,
            ),
          ),
        ],
      ],
    );
  }
}
