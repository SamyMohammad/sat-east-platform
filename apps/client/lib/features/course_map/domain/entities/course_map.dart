import 'package:equatable/equatable.dart';

/// [preview]: a student without an enrolment (free topics only). [staff]: a
/// teacher's read-only preview, every topic open and nothing recorded.
enum CourseAccess { full, preview, staff }

enum TopicStatus { completed, open, locked }

/// Why a topic is locked.
sealed class LockReason extends Equatable {
  const LockReason();
}

/// Locked until the quiz of the topic titled [afterTitle] is passed.
final class PreviousQuiz extends LockReason {
  const PreviousQuiz(this.afterTitle);

  final String afterTitle;

  @override
  List<Object?> get props => [afterTitle];
}

final class NeedsAccess extends LockReason {
  const NeedsAccess();

  @override
  List<Object?> get props => const [];
}

/// The student's map of one course: units of topics with progress state.
class CourseMap extends Equatable {
  const CourseMap({
    required this.courseId,
    required this.slug,
    required this.title,
    required this.continueTopic,
    required this.units,
    this.access = CourseAccess.full,
  });

  final String courseId;
  final String slug;
  final String title;
  final ContinueTopic? continueTopic;
  final List<MapUnit> units;
  final CourseAccess access;

  /// Topics passed across every unit.
  int get passedCount => units.fold(0, (sum, unit) => sum + unit.passedCount);

  /// Passed topics have cleared the prerequisites for practice.
  Set<String> get practiceOpenTopicIds => {
    if (access == CourseAccess.full)
      for (final unit in units)
        for (final topic in unit.topics)
          if (topic.status == TopicStatus.completed) topic.id,
  };

  /// Topics the student cannot open yet.
  Set<String> get lockedTopicIds => {
    for (final unit in units)
      for (final topic in unit.topics)
        if (topic.status == TopicStatus.locked) topic.id,
  };

  /// Every topic in the course.
  int get topicCount => units.fold(0, (sum, unit) => sum + unit.topics.length);

  @override
  List<Object?> get props => [
    courseId,
    slug,
    title,
    continueTopic,
    units,
    access,
  ];
}

/// The topic the "Continue" action should open.
class ContinueTopic extends Equatable {
  const ContinueTopic({
    required this.topicId,
    required this.slug,
    required this.title,
    required this.unitTitle,
  });

  final String topicId;
  final String slug;
  final String title;
  final String? unitTitle;

  @override
  List<Object?> get props => [topicId, slug, title, unitTitle];
}

/// A unit; [title] is null for topics that sit outside any unit.
class MapUnit extends Equatable {
  const MapUnit({required this.title, required this.topics});

  final String? title;
  final List<MapTopic> topics;

  /// Topics in this unit whose quiz is passed.
  int get passedCount =>
      topics.where((topic) => topic.status == TopicStatus.completed).length;

  @override
  List<Object?> get props => [title, topics];
}

class MapTopic extends Equatable {
  const MapTopic({
    required this.id,
    required this.slug,
    required this.title,
    required this.sortLabel,
    required this.isFreePreview,
    required this.status,
    required this.lockReason,
    this.bestScorePct,
    this.isDraft = false,
  });

  final String id;
  final String slug;
  final String title;
  final String sortLabel;
  final bool isFreePreview;
  final TopicStatus status;
  final LockReason? lockReason;

  /// Best quiz score in percent; null when the topic has no score yet.
  final int? bestScorePct;

  /// Not published yet; only in a staff preview.
  final bool isDraft;

  @override
  List<Object?> get props => [
    id,
    slug,
    title,
    sortLabel,
    isFreePreview,
    status,
    lockReason,
    bestScorePct,
    isDraft,
  ];
}
