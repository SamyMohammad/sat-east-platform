import 'package:equatable/equatable.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';

sealed class HomeSummary extends Equatable {
  const HomeSummary(this.firstName);
  final String firstName;
  @override
  List<Object?> get props => [firstName];
}

final class HomeReady extends HomeSummary {
  const HomeReady({
    required String firstName,
    required this.courseTitle,
    required this.unitTitle,
    required this.topic,
    required this.topicSortLabel,
    required this.step,
    required this.firstRun,
    required this.passed,
    required this.total,
    required this.expiry,
    this.recent,
    this.focus,
    this.nextTopicTitle,
    this.runningMockGroupId,
  }) : super(firstName);

  final String courseTitle;
  final String unitTitle;
  final ContinueTopic topic;
  final String topicSortLabel;
  final CurrentStep step;
  final bool firstRun;
  final int passed;
  final int total;
  final ExpiryWarning? expiry;

  /// Answers in the recent window. Null when skills could not be loaded.
  final HomeRecentStats? recent;

  /// The skill that costs the student most. Null when there is none or
  /// skills could not be loaded.
  final HomeFocusSkill? focus;

  /// Title of the topic that opens after the current topic's quiz, if any.
  final String? nextTopicTitle;

  /// The mock whose clock is running. Null when there is none or it could
  /// not be read.
  final String? runningMockGroupId;

  @override
  List<Object?> get props => [
    ...super.props,
    courseTitle,
    unitTitle,
    topic,
    topicSortLabel,
    step,
    firstRun,
    passed,
    total,
    expiry,
    recent,
    focus,
    nextTopicTitle,
    runningMockGroupId,
  ];
}

final class HomeFinished extends HomeSummary {
  const HomeFinished(
    super.firstName,
    this.courseTitle,
    this.total, {
    this.runningMockGroupId,
  });
  final String courseTitle;
  final int total;

  /// As [HomeReady.runningMockGroupId].
  final String? runningMockGroupId;
  @override
  List<Object?> get props => [
    ...super.props,
    courseTitle,
    total,
    runningMockGroupId,
  ];
}

final class HomeExpired extends HomeSummary {
  const HomeExpired(super.firstName);
}

final class HomeNotEnrolled extends HomeSummary {
  const HomeNotEnrolled(super.firstName);
}

final class ExpiryWarning extends Equatable {
  const ExpiryWarning(this.daysLeft, this.expiresAt);
  final int daysLeft;
  final DateTime expiresAt;
  @override
  List<Object?> get props => [daysLeft, expiresAt];
}

/// Graded answers in the last [windowDays] days and how many were correct.
final class HomeRecentStats extends Equatable {
  const HomeRecentStats({
    required this.answers,
    required this.correct,
    required this.windowDays,
  });
  final int answers;
  final int correct;
  final int windowDays;

  /// Percent correct, or null while there are no answers.
  int? get accuracyPct =>
      answers <= 0 ? null : (correct / answers * 100).round();

  @override
  List<Object?> get props => [answers, correct, windowDays];
}

/// The weakest skill, with where to practise it.
final class HomeFocusSkill extends Equatable {
  const HomeFocusSkill({
    required this.name,
    required this.missed,
    required this.attempts,
    required this.topicId,
  });
  final String name;
  final int missed;
  final int attempts;
  final String topicId;

  @override
  List<Object?> get props => [name, missed, attempts, topicId];
}
