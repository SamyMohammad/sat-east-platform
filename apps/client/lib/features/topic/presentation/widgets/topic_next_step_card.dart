import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_lock_line.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The topic page's one primary action: what to do next, why, and the
/// button that does it. Without [actionLabel] the step is waiting (a
/// cooldown, homework first) and [lockLine] says on what. [complete] shows
/// the passed state instead, with no action.
class TopicNextStepCard extends StatelessWidget {
  const TopicNextStepCard({
    required this.title,
    super.key,
    this.body,
    this.actionLabel,
    this.actionIcon = AppIcons.forward,
    this.onAction,
    this.lockLine,
    this.complete = false,
  });

  final String title;
  final String? body;
  final String? actionLabel;
  final IconData actionIcon;
  final VoidCallback? onAction;
  final String? lockLine;
  final bool complete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final accent = complete ? colors.correct : colors.brand;
    final label = actionLabel;
    final lock = lockLine;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: complete ? colors.correctWash : colors.surface,
        border: Border.all(
          color: complete ? colors.correctLine : colors.brandLine,
          width: AppStroke.badge,
        ),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.s2,
          children: [
            Row(
              spacing: AppSpace.s2,
              children: [
                Icon(
                  complete ? AppIcons.completed : AppIcons.forward,
                  size: AppSize.iconStatus,
                  color: accent,
                ),
                Flexible(
                  child: Text(
                    (complete ? TopicCopy.topicComplete : TopicCopy.nextStep)
                        .toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w700,
                      letterSpacing: AppTracking.caps,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(color: colors.ink),
              textDirection: TextDirection.ltr,
            ),
            if (body case final body?)
              Text(
                body,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.inkSecondary,
                ),
              ),
            if (lock != null) TopicLockLine(lock),
            if (label != null) ...[
              const SizedBox(height: AppSpace.s2),
              LoadingButton(
                label: label,
                icon: actionIcon,
                onPressed: onAction,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
