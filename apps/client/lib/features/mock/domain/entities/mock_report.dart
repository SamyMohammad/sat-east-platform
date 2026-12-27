import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/attempts/skill_result.dart';
import 'package:sat_east_client/features/attempt_review/domain/entities/attempt_review.dart';

/// One question of the report with its original place in the exam.
final class MockReportQuestion extends Equatable {
  const MockReportQuestion({
    required this.moduleNo,
    required this.number,
    required this.question,
  });

  final int moduleNo;

  /// 1-based position inside its module.
  final int number;
  final ReviewQuestion question;

  @override
  List<Object?> get props => [moduleNo, number, question];
}

/// The basic mock report below the score: accuracy per skill and every
/// question, wrong ones first.
final class MockReport extends Equatable {
  const MockReport({
    required this.skills,
    required this.missed,
    required this.correct,
    required this.keysVisible,
    this.mockNumber,
  });

  /// The mock's rank on the hub ("Mock exam 2"), when it could be read.
  final int? mockNumber;

  final List<SkillResult> skills;

  /// Incorrect and unanswered questions.
  final List<MockReportQuestion> missed;
  final List<MockReportQuestion> correct;
  final bool keysVisible;

  @override
  List<Object?> get props => [skills, missed, correct, keysVisible, mockNumber];
}

/// Merges the two module reviews: skills summed by code and sorted by name
/// then code (the server's order); questions split into missed and correct,
/// each ordered by module then position.
MockReport buildMockReport(
  List<({int moduleNo, AttemptReview review})> modules, {
  int? mockNumber,
}) {
  final ordered = [...modules]
    ..sort((a, b) => a.moduleNo.compareTo(b.moduleNo));
  final missed = <MockReportQuestion>[];
  final correct = <MockReportQuestion>[];
  final skills = <String, SkillResult>{};
  var keysVisible = true;
  for (final (:moduleNo, :review) in ordered) {
    keysVisible = keysVisible && review.keysVisible;
    for (final skill in review.skills) {
      final seen = skills[skill.code];
      skills[skill.code] = seen == null
          ? skill
          : SkillResult(
              code: skill.code,
              name: seen.name,
              correct: seen.correct + skill.correct,
              total: seen.total + skill.total,
            );
    }
    for (var i = 0; i < review.questions.length; i++) {
      final question = review.questions[i];
      (question.isCorrect ? correct : missed).add(
        MockReportQuestion(
          moduleNo: moduleNo,
          number: i + 1,
          question: question,
        ),
      );
    }
  }
  final merged = skills.values.toList()
    ..sort((a, b) {
      final byName = a.name.compareTo(b.name);
      return byName != 0 ? byName : a.code.compareTo(b.code);
    });
  return MockReport(
    skills: List.unmodifiable(merged),
    missed: List.unmodifiable(missed),
    correct: List.unmodifiable(correct),
    keysVisible: keysVisible,
    mockNumber: mockNumber,
  );
}
