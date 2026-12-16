import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/homework/presentation/homework_copy.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_lock_line.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The homework step's body: its score and report once submitted, otherwise
/// the start / continue action or what unlocks it. [showAction] is false
/// while homework is the next step, because the next-step card holds both.
class TopicHomeworkStep extends StatelessWidget {
  const TopicHomeworkStep({
    required this.homework,
    super.key,
    this.onStart,
    this.onReport,
    this.showAction = true,
  });
  final TopicHomework homework;
  final VoidCallback? onStart;
  final ValueChanged<String>? onReport;
  final bool showAction;

  @override
  Widget build(BuildContext context) {
    final state = homework.state;
    if (state == HomeworkState.skipped) return const SizedBox.shrink();
    final attemptId = homework.attemptId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.s2,
      children: [
        if (state == HomeworkState.submitted) ...[
          Text(HomeworkCopy.submitted(homework.scorePct ?? 0)),
          TextButton(
            onPressed: attemptId == null || onReport == null
                ? null
                : () => onReport!(attemptId),
            child: const Text(HomeworkCopy.viewReport),
          ),
        ] else if (!showAction)
          // The next-step card says what to do; nothing to repeat here.
          const SizedBox.shrink()
        else if (state == HomeworkState.lockedByPractice)
          const TopicLockLine(HomeworkCopy.practiceNeeded)
        else
          LoadingButton(
            label: homeworkActionLabel(homework),
            variant: AppButtonVariant.secondary,
            onPressed: onStart,
          ),
      ],
    );
  }
}

/// Start or continue, with the answered count once started.
String homeworkActionLabel(TopicHomework homework) =>
    homework.state == HomeworkState.inProgress
    ? HomeworkCopy.continueHomework(homework.answered, homework.total ?? 0)
    : HomeworkCopy.start;
