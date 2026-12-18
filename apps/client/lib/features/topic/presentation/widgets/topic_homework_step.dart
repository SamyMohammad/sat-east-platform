import 'package:flutter/material.dart';
import 'package:sat_east_client/features/homework/presentation/homework_copy.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The homework step's body: the report link once submitted, otherwise the
/// start or continue button, primary while homework is the next step. A
/// homework still waiting on practice has no button; the tile's line says why.
class TopicHomeworkStep extends StatelessWidget {
  const TopicHomeworkStep({
    required this.homework,
    required this.current,
    super.key,
    this.onStart,
    this.onReport,
  });

  final TopicHomework homework;
  final bool current;
  final VoidCallback? onStart;
  final ValueChanged<String>? onReport;

  @override
  Widget build(BuildContext context) {
    final attemptId = homework.attemptId;
    return switch (homework.state) {
      HomeworkState.skipped ||
      HomeworkState.lockedByPractice => const SizedBox.shrink(),
      HomeworkState.submitted => LoadingButton(
        label: HomeworkCopy.viewReport,
        variant: AppButtonVariant.secondary,
        onPressed: attemptId == null || onReport == null
            ? null
            : () => onReport!(attemptId),
      ),
      HomeworkState.available || HomeworkState.inProgress => LoadingButton(
        label: homeworkActionLabel(homework),
        variant: current
            ? AppButtonVariant.primary
            : AppButtonVariant.secondary,
        onPressed: onStart,
      ),
    };
  }
}

/// Start or continue, with the answered count once started.
String homeworkActionLabel(TopicHomework homework) =>
    homework.state == HomeworkState.inProgress
    ? HomeworkCopy.continueHomework(homework.answered, homework.total ?? 0)
    : HomeworkCopy.start;
