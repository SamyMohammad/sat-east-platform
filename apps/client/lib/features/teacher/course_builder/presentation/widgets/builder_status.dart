import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';

/// "Draft" is the loud one, an amber pill; "Published" is the quiet default.
class BuilderStatus extends StatelessWidget {
  const BuilderStatus({required this.isPublished, super.key});
  final bool isPublished;

  @override
  Widget build(BuildContext context) {
    final scheme = context.appColors;
    final theme = Theme.of(context);
    if (isPublished) {
      return Text(
        'Published',
        maxLines: 1,
        style: theme.textTheme.bodySmall?.copyWith(color: scheme.inkSecondary),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.warm,
        border: Border.all(color: scheme.warmLine),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s3,
          vertical: AppSpace.s1,
        ),
        child: Text(
          'Draft',
          maxLines: 1,
          style: theme.textTheme.labelMedium?.copyWith(
            color: scheme.warmInk,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
