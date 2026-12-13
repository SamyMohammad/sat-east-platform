import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/attempts/attempt_question.dart';

/// One question of a finished attempt report: the student's answer and, when
/// the server allows it, the key and explanation. Shared by the quiz /
/// homework report and the mock report.
class ReviewQuestion extends Equatable {
  const ReviewQuestion({
    required this.id,
    required this.stemMd,
    required this.choices,
    required this.myAnswer,
    required this.isCorrect,
    required this.timeMs,
    this.key,
    this.explanationMd,
  });
  final String id;
  final String stemMd;
  final List<AttemptChoice> choices;
  final String? myAnswer;
  final bool isCorrect;
  final int timeMs;
  final String? key;
  final String? explanationMd;
  @override
  List<Object?> get props => [
    id,
    stemMd,
    choices,
    myAnswer,
    isCorrect,
    timeMs,
    key,
    explanationMd,
  ];
}
