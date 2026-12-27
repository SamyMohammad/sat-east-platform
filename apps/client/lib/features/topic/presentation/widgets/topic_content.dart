import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_hues.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/homework/presentation/homework_copy.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_link.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_steps.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_header.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_homework_step.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_notes_step.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_passed_card.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_practice_step.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_quiz_step.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_step_line.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_step_tile.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_video_step.dart';

/// The topic page: header, the "Topic passed" card once the quiz is passed,
/// then one path of steps where the current step is the only open card.
class TopicContent extends StatelessWidget {
  const TopicContent({
    required this.topic,
    required this.onPractice,
    required this.onQuiz,
    super.key,
    this.onReview,
    this.title,
    this.onNotes,
    this.onVideo,
    this.onHomework,
    this.onReport,
    this.onNextTopic,
    this.onBackToCourse,
    this.currentCardKey,
  });

  final TopicDetail topic;
  final String? title;
  final VoidCallback onPractice;
  final VoidCallback onQuiz;
  final VoidCallback? onReview;
  final ValueChanged<TopicNote>? onNotes;
  final ValueChanged<TopicVideo>? onVideo;
  final VoidCallback? onHomework;
  final ValueChanged<String>? onReport;
  final ValueChanged<TopicLink>? onNextTopic;
  final VoidCallback? onBackToCourse;
  final Key? currentCardKey;

  @override
  Widget build(BuildContext context) {
    final steps = topicStepsOf(topic);
    final hasCurrent = steps.any(
      (step) => step.state == TopicStepState.current,
    );
    final done = steps.where((s) => s.state == TopicStepState.done).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s6,
      children: [
        TopicHeader(
          sortLabel: topic.sortLabel,
          title: title ?? topic.title,
          done: done,
          total: steps.length,
        ),
        if (topic.quiz.passed && !topic.staffPreview)
          TopicPassedCard(
            bestScorePct: topic.quiz.bestScorePct,
            nextTopic: topic.nextTopic,
            onNextTopic: onNextTopic,
            onBackToCourse: onBackToCourse,
          ),
        if (topic.staffPreview) const _StaffNote(),
        if (steps.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, step) in steps.indexed)
                _tile(
                  context,
                  step,
                  last: i == steps.length - 1,
                  hasCurrent: hasCurrent,
                ),
            ],
          ),
      ],
    );
  }

  Widget _tile(
    BuildContext context,
    TopicStepEntry step, {
    required bool last,
    required bool hasCurrent,
  }) {
    final current = step.state == TopicStepState.current;
    final locked = step.state == TopicStepState.locked;
    final (icon, hue, name) = switch (step.kind) {
      TopicStepKind.video => (AppIcons.video, SubjectHue.blue, TopicCopy.video),
      TopicStepKind.notes => (AppIcons.notes, SubjectHue.teal, TopicCopy.notes),
      TopicStepKind.practice => (
        AppIcons.workedExample,
        SubjectHue.violet,
        TopicCopy.practice,
      ),
      TopicStepKind.homework => (
        AppIcons.homework,
        SubjectHue.amber,
        HomeworkCopy.title,
      ),
      TopicStepKind.quiz => (AppIcons.quiz, SubjectHue.rose, TopicCopy.quiz),
    };
    return TopicStepTile(
      key: current && currentCardKey != null
          ? currentCardKey
          : ValueKey((step.kind, step.state)),
      compact: hasCurrent && step.state == TopicStepState.done,
      showExpandedSummary:
          step.kind != TopicStepKind.notes || topic.notes.length != 1,
      icon: icon,
      hue: hue,
      title: name,
      state: step.state,
      line: topicStepLine(context, topic, step),
      last: last,
      status: currentStatusOf(topic, step.kind),
      strongLine:
          current &&
          currentStatusOf(topic, step.kind) != TopicCurrentStatus.upNext,
      children: locked ? const [] : [_body(step.kind, current: current)],
    );
  }

  Widget _body(TopicStepKind kind, {required bool current}) => switch (kind) {
    TopicStepKind.video => TopicVideoStep(
      videos: topic.videos,
      topicTitle: topic.title,
      onOpen: onVideo,
      resume: switch (currentStepOf(topic)) {
        VideoStep(:final video) when current => video,
        _ => null,
      },
    ),
    TopicStepKind.notes => TopicNotesStep(
      notes: topic.notes,
      topicTitle: topic.title,
      onOpen: onNotes,
      current: current,
    ),
    TopicStepKind.practice => TopicPracticeStep(
      count: topic.practiceCount,
      min: topic.practiceMin,
      current: current,
      onPractice: onPractice,
    ),
    TopicStepKind.homework => TopicHomeworkStep(
      homework: topic.homework,
      current: current,
      onStart: onHomework,
      onReport: onReport,
    ),
    TopicStepKind.quiz => TopicQuizStep(
      quiz: topic.quiz,
      passMark: topic.passMark,
      current: current,
      onQuiz: onQuiz,
      onReview: onReview,
    ),
  };
}

/// A teacher's preview: practice, homework and the quiz are student-only.
class _StaffNote extends StatelessWidget {
  const _StaffNote();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.line),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.s3,
          children: [
            Icon(AppIcons.teacher, color: colors.inkSecondary),
            const Expanded(child: Text(TopicCopy.staffOnlyStudents)),
          ],
        ),
      ),
    );
  }
}
