import 'package:equatable/equatable.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_link.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';

enum TopicStatus { open, completed }

class TopicDetail extends Equatable {
  const TopicDetail({
    required this.id,
    required this.title,
    required this.sortLabel,
    required this.status,
    required this.practiceCount,
    required this.practiceMin,
    required this.quiz,
    this.homework = const TopicHomework(state: HomeworkState.skipped),
    this.notes = const [],
    this.notesDone = true,
    this.videos = const [],
    this.videoDone = true,
    this.staffPreview = false,
    this.nextTopic,
    this.passMark,
  });

  final String id;
  final String title;
  final String sortLabel;
  final TopicStatus status;
  final int practiceCount;
  final int practiceMin;
  final QuizStatus quiz;
  final TopicHomework homework;
  final List<TopicNote> notes;
  final bool notesDone;
  final List<TopicVideo> videos;
  final bool videoDone;

  /// A teacher's read-only preview: nothing is gated or recorded, and
  /// practice, homework and the quiz stay student-only.
  final bool staffPreview;

  /// The topic after this one, when the student can open it.
  final TopicLink? nextTopic;

  /// The quiz pass mark in percent, from server settings.
  final int? passMark;

  bool get notesLockedByVideo => videos.isNotEmpty && !videoDone;
  bool get practiceLockedByVideo => notesLockedByVideo;

  bool get practiceComplete => practiceCount >= practiceMin;

  bool get practiceLockedByNotes => notes.isNotEmpty && !notesDone;

  @override
  List<Object?> get props => [
    id,
    title,
    sortLabel,
    status,
    practiceCount,
    practiceMin,
    quiz,
    homework,
    notes,
    notesDone,
    videos,
    videoDone,
    staffPreview,
    nextTopic,
    passMark,
  ];
}

sealed class QuizStatus extends Equatable {
  const QuizStatus({this.bestScorePct, this.passed = false});

  final double? bestScorePct;
  final bool passed;

  @override
  List<Object?> get props => [bestScorePct, passed];
}

final class QuizAvailable extends QuizStatus {
  const QuizAvailable({super.bestScorePct, super.passed});
}

final class QuizInProgress extends QuizStatus {
  const QuizInProgress({
    required this.attemptId,
    super.bestScorePct,
    super.passed,
  });

  final String attemptId;

  @override
  List<Object?> get props => [...super.props, attemptId];
}

final class QuizPracticeNeeded extends QuizStatus {
  const QuizPracticeNeeded({
    required this.count,
    required this.min,
    super.bestScorePct,
    super.passed,
  });

  final int count;
  final int min;

  int get remaining => min - count;

  @override
  List<Object?> get props => [...super.props, count, min];
}

final class QuizCooldown extends QuizStatus {
  const QuizCooldown({
    required this.availableAt,
    super.bestScorePct,
    super.passed,
  });

  final DateTime availableAt;

  @override
  List<Object?> get props => [...super.props, availableAt];
}

final class QuizHomeworkNeeded extends QuizStatus {
  const QuizHomeworkNeeded({super.bestScorePct, super.passed});
}

final class QuizReviewNeeded extends QuizStatus {
  const QuizReviewNeeded({
    this.availableAt,
    this.started = false,
    this.answered = 0,
    this.total = 0,
    super.bestScorePct,
    super.passed,
  });

  final DateTime? availableAt;

  /// A review set has been drawn; [answered] of [total] questions are final.
  final bool started;
  final int answered;
  final int total;

  @override
  List<Object?> get props => [
    ...super.props,
    availableAt,
    started,
    answered,
    total,
  ];
}
