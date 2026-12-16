import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';

/// A lock icon and what unlocks the step, in secondary ink.
class TopicLockLine extends StatelessWidget {
  const TopicLockLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.s2,
      children: [
        Icon(
          AppIcons.locked,
          size: AppSize.iconStatus,
          color: colors.inkSecondary,
        ),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: colors.inkSecondary),
          ),
        ),
      ],
    );
  }
}
