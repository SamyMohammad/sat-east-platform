import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/attempts/review_question.dart';
import 'package:sat_east_client/core/attempts/skill_result.dart';

export 'package:sat_east_client/core/attempts/review_question.dart'
    show ReviewQuestion;

class AttemptReview extends Equatable {
  const AttemptReview({
    required this.scoreRaw,
    required this.scoreTotal,
    required this.scorePct,
    required this.keysVisible,
    required this.questions,
    this.skills = const [],
    this.passMark,
    this.passed,
  });
  final int scoreRaw;
  final int scoreTotal;
  final double scorePct;
  final bool keysVisible;
  final int? passMark;
  final bool? passed;
  final List<ReviewQuestion> questions;
  final List<SkillResult> skills;
  @override
  List<Object?> get props => [
    scoreRaw,
    scoreTotal,
    scorePct,
    keysVisible,
    passMark,
    passed,
    questions,
    skills,
  ];
}
