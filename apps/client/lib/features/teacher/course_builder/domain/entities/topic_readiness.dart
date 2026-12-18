import 'package:equatable/equatable.dart';

/// The five steps of a topic's locked student path, in order.
enum TopicStep { video, notes, practice, homework, quiz }

/// How a step stands against what students need.
enum StepLevel { ready, belowTarget, blocksStudents }

/// Server-side counts for one topic plus the settings thresholds (CRS-02).
///
/// Only Practice carries the gate: homework and the quiz stay locked until a
/// student has answered `practiceMin` distinct practice questions, so a pool
/// smaller than `practiceMin` blocks them for good. Video and notes are
/// exempt when no ready asset exists, so they never block.
class TopicReadiness extends Equatable {
  const TopicReadiness({
    required this.videos,
    required this.notes,
    required this.practice,
    required this.quiz,
    required this.practiceMin,
    required this.homeworkSize,
    required this.quizSize,
  });

  final int videos;
  final int notes;
  final int practice;
  final int quiz;
  final int practiceMin;
  final int homeworkSize;
  final int quizSize;

  StepLevel level(TopicStep step) => switch (step) {
    TopicStep.video => videos >= 1 ? StepLevel.ready : StepLevel.belowTarget,
    TopicStep.notes => notes >= 1 ? StepLevel.ready : StepLevel.belowTarget,
    TopicStep.practice =>
      practice >= practiceMin ? StepLevel.ready : StepLevel.blocksStudents,
    TopicStep.homework =>
      practice >= homeworkSize ? StepLevel.ready : StepLevel.belowTarget,
    TopicStep.quiz =>
      quiz >= quizSize
          ? StepLevel.ready
          : quiz == 0
          ? StepLevel.blocksStudents
          : StepLevel.belowTarget,
  };

  int get stepsReady =>
      TopicStep.values.where((s) => level(s) == StepLevel.ready).length;

  bool get isComplete => stepsReady == TopicStep.values.length;

  /// Steps at [StepLevel.blocksStudents], in path order.
  List<TopicStep> get blockingSteps => _stepsAt(StepLevel.blocksStudents);

  /// Steps at [StepLevel.belowTarget] (not blocking), in path order.
  List<TopicStep> get shortSteps => _stepsAt(StepLevel.belowTarget);

  /// Published questions or ready assets behind [step]. Homework draws from
  /// the practice pool, so it reports the practice count.
  int count(TopicStep step) => switch (step) {
    TopicStep.video => videos,
    TopicStep.notes => notes,
    TopicStep.practice => practice,
    TopicStep.homework => practice,
    TopicStep.quiz => quiz,
  };

  /// What [count] must reach for [step] to be ready.
  int target(TopicStep step) => switch (step) {
    TopicStep.video => 1,
    TopicStep.notes => 1,
    TopicStep.practice => practiceMin,
    TopicStep.homework => homeworkSize,
    TopicStep.quiz => quizSize,
  };

  /// Items still needed to reach ready; never negative. Homework draws from
  /// the practice pool, so its gap is `homeworkSize - practice`.
  int gap(TopicStep step) {
    final needed = switch (step) {
      TopicStep.video => 1 - videos,
      TopicStep.notes => 1 - notes,
      TopicStep.practice => practiceMin - practice,
      TopicStep.homework => homeworkSize - practice,
      TopicStep.quiz => quizSize - quiz,
    };
    return needed < 0 ? 0 : needed;
  }

  List<TopicStep> _stepsAt(StepLevel target) =>
      TopicStep.values.where((s) => level(s) == target).toList();

  @override
  List<Object?> get props => [
    videos,
    notes,
    practice,
    quiz,
    practiceMin,
    homeworkSize,
    quizSize,
  ];
}
