import 'package:equatable/equatable.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_step_kinds.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';

export 'package:sat_east_client/features/topic/domain/entities/topic_step_kinds.dart';

/// The step a student is on inside a topic: video, notes, practice,
/// homework, then quiz.
sealed class CurrentStep extends Equatable {
  const CurrentStep(this.steps);

  /// The steps this topic has (`topicStepKindsOf`).
  final List<TopicStepKind> steps;

  TopicStepKind get kind;

  /// Position among [steps], from 1; 0 when the topic does not show this
  /// step (a staff preview).
  int get index => steps.indexOf(kind) + 1;

  int get total => steps.length;

  @override
  List<Object?> get props => [steps];
}

final class VideoStep extends CurrentStep {
  const VideoStep(
    this.video, {
    List<TopicStepKind> steps = TopicStepKind.values,
  }) : super(steps);
  final TopicVideo video;
  @override
  TopicStepKind get kind => TopicStepKind.video;
  @override
  List<Object?> get props => [...super.props, video];
}

final class NotesStep extends CurrentStep {
  const NotesStep(this.note, {List<TopicStepKind> steps = TopicStepKind.values})
    : super(steps);
  final TopicNote note;
  @override
  TopicStepKind get kind => TopicStepKind.notes;
  @override
  List<Object?> get props => [...super.props, note];
}

final class PracticeStep extends CurrentStep {
  const PracticeStep(
    this.count,
    this.min, {
    List<TopicStepKind> steps = TopicStepKind.values,
  }) : super(steps);
  final int count;
  final int min;
  @override
  TopicStepKind get kind => TopicStepKind.practice;
  @override
  List<Object?> get props => [...super.props, count, min];
}

final class HomeworkStep extends CurrentStep {
  const HomeworkStep(
    this.homework, {
    List<TopicStepKind> steps = TopicStepKind.values,
  }) : super(steps);
  final TopicHomework homework;
  @override
  TopicStepKind get kind => TopicStepKind.homework;
  @override
  List<Object?> get props => [...super.props, homework];
}

final class QuizStep extends CurrentStep {
  const QuizStep(this.quiz, {List<TopicStepKind> steps = TopicStepKind.values})
    : super(steps);
  final QuizStatus quiz;
  @override
  TopicStepKind get kind => TopicStepKind.quiz;
  @override
  List<Object?> get props => [...super.props, quiz];
}

CurrentStep currentStepOf(TopicDetail topic) {
  final steps = topicStepKindsOf(topic);
  if (!topic.videoDone && topic.videos.isNotEmpty) {
    return VideoStep(
      topic.videos.firstWhere(
        (video) => !video.done && video.pct < 100,
        orElse: () => topic.videos.first,
      ),
      steps: steps,
    );
  }
  if (!topic.notesDone && topic.notes.isNotEmpty) {
    return NotesStep(topic.notes.first, steps: steps);
  }
  if (topic.practiceCount < topic.practiceMin) {
    return PracticeStep(
      topic.practiceCount,
      topic.practiceMin,
      steps: steps,
    );
  }
  return switch (topic.homework.state) {
    HomeworkState.submitted || HomeworkState.skipped => QuizStep(
      topic.quiz,
      steps: steps,
    ),
    HomeworkState.lockedByPractice ||
    HomeworkState.available ||
    HomeworkState.inProgress => HomeworkStep(topic.homework, steps: steps),
  };
}
