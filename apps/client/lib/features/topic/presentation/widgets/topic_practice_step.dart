import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/shared/widgets/app_progress.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The practice step's body. While practice is the next step it shows the
/// progress bar and the primary button; a finished step offers "Practice
/// more" as a secondary button.
class TopicPracticeStep extends StatelessWidget {
  const TopicPracticeStep({
    required this.count,
    required this.min,
    required this.current,
    required this.onPractice,
    super.key,
  });

  final int count;
  final int min;
  final bool current;
  final VoidCallback onPractice;

  @override
  Widget build(BuildContext context) {
    final complete = count >= min;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s4,
      children: [
        if (!complete)
          AppProgress(
            label: TopicCopy.practiceProgress(count, min),
            value: min == 0 ? 1 : count / min,
          ),
        LoadingButton(
          label: complete
              ? TopicCopy.practiceMore
              : count > 0
              ? TopicCopy.continuePractice
              : TopicCopy.startPractice,
          variant: current
              ? AppButtonVariant.primary
              : AppButtonVariant.secondary,
          onPressed: onPractice,
        ),
      ],
    );
  }
}
