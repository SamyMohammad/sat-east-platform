import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';

/// One short bar per step; the first [done] of [total] are filled.
/// Decorative: the caller's text says "step N of M".
class StepSegments extends StatelessWidget {
  const StepSegments({required this.done, required this.total, super.key});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final rail = context.appColors.rail;
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < total; i++) ...[
            if (i > 0) const SizedBox(width: AppSize.progressSegmentGap),
            Expanded(
              child: Container(
                key: ValueKey('mini-step-$i'),
                height: AppSize.miniStep,
                decoration: BoxDecoration(
                  color: i < done ? rail : rail.withValues(alpha: .25),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
