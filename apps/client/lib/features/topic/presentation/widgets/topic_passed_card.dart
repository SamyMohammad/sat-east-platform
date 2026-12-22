import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_link.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// Shown above the path once the quiz is passed: the best score and the way
/// on. The button goes to [nextTopic], or back to the course without one.
/// This is the page's only primary button then.
class TopicPassedCard extends StatelessWidget {
  const TopicPassedCard({
    super.key,
    this.bestScorePct,
    this.nextTopic,
    this.onNextTopic,
    this.onBackToCourse,
  });

  final double? bestScorePct;
  final TopicLink? nextTopic;
  final ValueChanged<TopicLink>? onNextTopic;
  final VoidCallback? onBackToCourse;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final next = nextTopic;
    final score = bestScorePct;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.correctWash,
        border: Border.all(color: colors.correctLine, width: AppStroke.badge),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.s2,
          children: [
            Row(
              spacing: AppSpace.s2,
              children: [
                Icon(
                  AppIcons.completed,
                  size: AppSize.iconSmall,
                  color: colors.correct,
                ),
                Flexible(
                  child: Semantics(
                    header: true,
                    child: Text(
                      TopicCopy.passedTitle,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: colors.ink,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (score != null)
              Text(
                TopicCopy.bestScore(score),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.inkSecondary,
                ),
              ),
            if (next != null)
              Text(
                TopicCopy.nextTopicLine(next.sortLabel, next.title),
                style: theme.textTheme.bodyMedium?.copyWith(color: colors.ink),
                textDirection: TextDirection.ltr,
              ),
            const SizedBox(height: AppSpace.s2),
            LoadingButton(
              label: next == null
                  ? TopicCopy.backToCourse
                  : TopicCopy.nextTopic,
              icon: next == null ? AppIcons.back : AppIcons.forward,
              onPressed: next == null
                  ? onBackToCourse
                  : onNextTopic == null
                  ? null
                  : () => onNextTopic!(next),
            ),
          ],
        ),
      ),
    );
  }
}
