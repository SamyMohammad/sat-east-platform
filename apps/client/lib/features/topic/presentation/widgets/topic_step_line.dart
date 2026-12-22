import 'package:flutter/material.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_steps.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_step_tile.dart';

/// The one line under a step's title: what to do (current), a summary
/// (done or open) or what unlocks it (locked).
String topicStepLine(
  BuildContext context,
  TopicDetail topic,
  TopicStepEntry step,
) => switch (step.state) {
  TopicStepState.current => _lead(context, topic, step.kind),
  TopicStepState.done || TopicStepState.open => _summary(topic, step.kind),
  TopicStepState.locked => _lock(context, topic, step.kind),
};

/// What a waiting quiz is waiting on, or null when it can be taken.
String? quizWaitLine(BuildContext context, QuizStatus quiz) => switch (quiz) {
  QuizPracticeNeeded() => TopicCopy.finishPracticeFirstSentence,
  QuizHomeworkNeeded() => TopicCopy.homeworkNeeded,
  QuizReviewNeeded(:final availableAt) =>
    availableAt == null
        ? TopicCopy.reviewNeeded
        : '${TopicCopy.reviewNeeded} ${TopicCopy.retakeOpens(
            formatLocalInstant(context, availableAt),
          )}',
  QuizCooldown(:final availableAt) => TopicCopy.cooldown(
    formatLocalInstant(context, availableAt),
  ),
  QuizAvailable() || QuizInProgress() => null,
};

String formatLocalInstant(BuildContext context, DateTime instant) {
  final local = instant.toLocal();
  final l10n = MaterialLocalizations.of(context);
  final time = l10n.formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '${l10n.formatMediumDate(local)} $time';
}

String _lead(BuildContext context, TopicDetail topic, TopicStepKind kind) =>
    switch (kind) {
      TopicStepKind.video => TopicCopy.videoLead(
        topic.videos,
        staff: topic.staffPreview,
        notesNext: topic.practiceLockedByNotes,
      ),
      TopicStepKind.notes => TopicCopy.notesLead(staff: topic.staffPreview),
      TopicStepKind.practice => TopicCopy.practiceLead(
        topic.practiceMin - topic.practiceCount,
      ),
      TopicStepKind.homework =>
        topic.homework.state == HomeworkState.lockedByPractice
            ? TopicCopy.finishPracticeFirstSentence
            : TopicCopy.homeworkLead,
      TopicStepKind.quiz =>
        quizWaitLine(context, topic.quiz) ??
            (topic.quiz is QuizInProgress
                ? TopicCopy.quizInProgressLead
                : TopicCopy.quizLead),
    };

String _summary(TopicDetail topic, TopicStepKind kind) => switch (kind) {
  TopicStepKind.video => TopicCopy.videoSummary(topic.videos),
  TopicStepKind.notes => TopicCopy.notesSummary(topic.notes),
  TopicStepKind.practice =>
    topic.practiceComplete
        ? TopicCopy.practiceAnswered(topic.practiceCount)
        : TopicCopy.practiceProgress(topic.practiceCount, topic.practiceMin),
  TopicStepKind.homework =>
    topic.homework.state == HomeworkState.submitted
        ? switch (topic.homework.scorePct) {
            final score? => TopicCopy.homeworkScore(score),
            null => TopicCopy.homeworkSubmitted,
          }
        : TopicCopy.homeworkNotSubmitted,
  TopicStepKind.quiz when topic.quiz is QuizInProgress && topic.quiz.passed =>
    TopicCopy.retakeInProgress,
  TopicStepKind.quiz => switch (topic.quiz.bestScorePct) {
    final score? => TopicCopy.bestScore(score),
    null => topic.quiz.passed ? TopicCopy.quizPassed : TopicCopy.quizNotTaken,
  },
};

String _lock(BuildContext context, TopicDetail topic, TopicStepKind kind) =>
    switch (kind) {
      TopicStepKind.video => TopicCopy.watchVideoFirst,
      TopicStepKind.notes => TopicCopy.watchVideoFirst,
      TopicStepKind.practice =>
        topic.practiceLockedByVideo
            ? TopicCopy.watchVideoFirst
            : TopicCopy.openNotesFirst,
      TopicStepKind.homework => TopicCopy.finishPracticeFirst,
      TopicStepKind.quiz => switch (topic.quiz) {
        QuizHomeworkNeeded() => TopicCopy.finishHomeworkFirst,
        QuizPracticeNeeded() => TopicCopy.finishPracticeFirst,
        final quiz =>
          quizWaitLine(context, quiz) ?? TopicCopy.finishPracticeFirst,
      },
    };

/// How the current step's card describes itself: ready, or why it waits.
TopicCurrentStatus currentStatusOf(TopicDetail topic, TopicStepKind kind) =>
    switch (kind) {
      TopicStepKind.quiz => switch (topic.quiz) {
        QuizCooldown() => TopicCurrentStatus.opensLater,
        QuizReviewNeeded() => TopicCurrentStatus.reviewNeeded,
        QuizPracticeNeeded() ||
        QuizHomeworkNeeded() => TopicCurrentStatus.waiting,
        QuizAvailable() || QuizInProgress() => TopicCurrentStatus.upNext,
      },
      TopicStepKind.homework =>
        topic.homework.state == HomeworkState.lockedByPractice
            ? TopicCurrentStatus.waiting
            : TopicCurrentStatus.upNext,
      TopicStepKind.video ||
      TopicStepKind.notes ||
      TopicStepKind.practice => TopicCurrentStatus.upNext,
    };
