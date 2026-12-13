import 'package:sat_east_client/core/attempts/skill_result.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/attempt_review/domain/entities/attempt_review.dart';
import 'package:sat_east_client/features/attempt_review/domain/repositories/attempt_review_repository.dart';
import 'package:sat_east_client/features/mock/domain/entities/mock_report.dart';

/// A reviewed question with a recognisable stem.
ReviewQuestion reviewQuestion(
  String id, {
  required bool correct,
  String? myAnswer = 'A',
  String? key = 'B',
  String? explanation = 'Because.',
}) => ReviewQuestion(
  id: id,
  stemMd: 'Stem $id',
  choices: const [],
  myAnswer: myAnswer,
  isCorrect: correct,
  timeMs: 1000,
  key: key,
  explanationMd: explanation,
);

AttemptReview fakeReview({
  required List<ReviewQuestion> questions,
  List<SkillResult> skills = const [],
  bool keysVisible = true,
}) => AttemptReview(
  scoreRaw: questions.where((q) => q.isCorrect).length,
  scoreTotal: questions.isEmpty ? 1 : questions.length,
  scorePct: 50,
  keysVisible: keysVisible,
  questions: questions,
  skills: skills,
);

/// Hand-written [AttemptReviewRepository]; results by attempt id.
class FakeAttemptReviewRepository implements AttemptReviewRepository {
  final results = <String, Result<AttemptReview>>{};
  final calls = <String>[];

  @override
  Future<Result<AttemptReview>> load(String attemptId) async {
    calls.add(attemptId);
    return results[attemptId] ?? const Failure(AppError('internal'));
  }
}

/// A small loaded report for widget tests: [missed] wrong and [correct] right
/// questions in module 1, numbered from 1.
MockReport fakeMockReport({int missed = 2, int correct = 3}) =>
    buildMockReport([
      (
        moduleNo: 1,
        review: fakeReview(
          skills: const [
            SkillResult(
              code: 'ALG',
              name: 'Linear equations',
              correct: 3,
              total: 5,
            ),
          ],
          questions: [
            for (var i = 0; i < missed + correct; i++)
              reviewQuestion('q${i + 1}', correct: i >= missed),
          ],
        ),
      ),
    ]);
