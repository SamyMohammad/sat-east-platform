import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_step_line.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The quiz step's body: best score (while it is the next step) and pass
/// mark, why a waiting quiz is waiting, and the start, resume or retake
/// button. The button is primary only while the quiz is the next step. There
/// is no button for a cooldown or a review: that action comes later.
class TopicQuizStep extends StatelessWidget {
  const TopicQuizStep({
    required this.quiz,
    required this.current,
    required this.onQuiz,
    super.key,
    this.passMark,
  });

  final QuizStatus quiz;
  final int? passMark;
  final bool current;
  final VoidCallback onQuiz;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: context.appColors.inkSecondary,
    );
    final best = quiz.bestScorePct;
    final mark = passMark;
    // The tile's line already carries what a current quiz waits on.
    final wait = current ? null : quizWaitLine(context, quiz);
    final label = switch (quiz) {
      QuizInProgress() => TopicCopy.resumeQuiz,
      QuizAvailable() =>
        quiz.passed ? TopicCopy.retakeQuiz : TopicCopy.startQuiz,
      _ => null,
    };
    final details = [
      if (current && best != null)
        Text(TopicCopy.bestScore(best), style: style),
      if (mark != null) Text(TopicCopy.passMarkLine(mark), style: style),
      if (wait != null) Text(wait, style: style),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...details,
        if (label != null) ...[
          if (details.isNotEmpty) const SizedBox(height: AppSpace.s4),
          LoadingButton(
            label: label,
            variant: current
                ? AppButtonVariant.primary
                : AppButtonVariant.secondary,
            onPressed: onQuiz,
          ),
        ],
      ],
    );
  }
}
