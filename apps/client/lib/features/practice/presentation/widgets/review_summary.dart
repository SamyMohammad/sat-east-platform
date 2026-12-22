import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/practice/presentation/review_copy.dart';
import 'package:sat_east_client/shared/widgets/app_illustration.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// End of a review. No score: after a resume the client does not know how the
/// earlier questions went.
class ReviewSummaryView extends StatelessWidget {
  const ReviewSummaryView({
    required this.total,
    required this.onBack,
    super.key,
  });

  final int total;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s4,
        children: [
          const AppIllustration(AppIllustrationName.practiceDone),
          Text(
            ReviewCopy.summaryTitle,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text(
            ReviewCopy.summaryBody(total),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          Text(
            ReviewCopy.summaryHint,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: context.appColors.inkSecondary,
            ),
          ),
          LoadingButton(
            label: ReviewCopy.backButton,
            expanded: true,
            onPressed: onBack,
          ),
        ],
      ),
    ),
  );
}
