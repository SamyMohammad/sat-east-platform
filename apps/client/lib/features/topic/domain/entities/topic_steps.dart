import 'package:equatable/equatable.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';

export 'package:sat_east_client/features/topic/domain/entities/topic_step_kinds.dart';

/// Where a student stands on one step.
///
/// [current] is the one step to do next; [locked] waits on an earlier step;
/// [open] can be done but is not the next step.
enum TopicStepState { done, current, open, locked }

final class TopicStepEntry extends Equatable {
  const TopicStepEntry(this.kind, this.state);

  final TopicStepKind kind;
  final TopicStepState state;

  @override
  List<Object?> get props => [kind, state];
}

/// The steps a topic shows, in order, each with its state.
///
/// A topic without videos or notes skips those steps, a skipped homework is
/// left out, and a staff preview shows only the video and notes. At most one
/// step is [TopicStepState.current]; none is once the quiz is passed.
List<TopicStepEntry> topicStepsOf(TopicDetail topic) {
  final next = currentStepOf(topic);
  final quiz = topic.quiz;
  final nextKind = switch (next) {
    VideoStep() => TopicStepKind.video,
    NotesStep() => TopicStepKind.notes,
    PracticeStep() => TopicStepKind.practice,
    HomeworkStep() => TopicStepKind.homework,
    QuizStep() => quiz.passed ? null : TopicStepKind.quiz,
  };
  final quizLocked = switch (quiz) {
    QuizAvailable() || QuizInProgress() => false,
    QuizPracticeNeeded() ||
    QuizHomeworkNeeded() ||
    QuizReviewNeeded() ||
    QuizCooldown() => true,
  };

  TopicStepEntry entry(
    TopicStepKind kind, {
    required bool done,
    bool locked = false,
  }) => TopicStepEntry(
    kind,
    kind == nextKind && !done
        ? TopicStepState.current
        : done
        ? TopicStepState.done
        : locked
        ? TopicStepState.locked
        : TopicStepState.open,
  );

  return [
    for (final kind in topicStepKindsOf(topic))
      switch (kind) {
        TopicStepKind.video => entry(kind, done: topic.videoDone),
        TopicStepKind.notes => entry(
          kind,
          done: topic.notesDone,
          locked: topic.notesLockedByVideo,
        ),
        TopicStepKind.practice => entry(
          kind,
          done: topic.practiceComplete,
          locked: topic.practiceLockedByVideo || topic.practiceLockedByNotes,
        ),
        TopicStepKind.homework => entry(
          kind,
          done: topic.homework.state == HomeworkState.submitted,
          locked: topic.homework.state == HomeworkState.lockedByPractice,
        ),
        TopicStepKind.quiz => entry(
          kind,
          done: quiz.passed,
          locked: quizLocked,
        ),
      },
  ];
}
