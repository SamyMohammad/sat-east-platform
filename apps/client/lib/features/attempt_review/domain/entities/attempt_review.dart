import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/attempts/review_question.dart';
import 'package:sat_east_client/core/attempts/skill_result.dart';

export 'package:sat_east_client/core/attempts/review_question.dart'
    show ReviewQuestion;

/// The marks an attempt had before a key correction raised them.
class RegradedFrom extends Equatable {
  const RegradedFrom({required this.raw, required this.pct});
  final int raw;
  final double pct;
  @override
  List<Object?> get props => [raw, pct];
}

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
    this.regraded,
  });
  final int scoreRaw;
  final int scoreTotal;
  final double scorePct;
  final bool keysVisible;
  final int? passMark;
  final bool? passed;

  /// The marks before a teacher corrected a key (GRD-04), or null.
  final RegradedFrom? regraded;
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
    regraded,
    questions,
    skills,
  ];
}
