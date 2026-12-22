import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/practice/domain/entities/practice.dart';

abstract interface class PracticeRepository {
  Future<Result<PracticeSet>> start(String topicId);

  /// Starts or resumes the review the server requires after a failed quiz.
  Future<Result<PracticeSet>> startReview(String topicId);

  Future<Result<void>> report(String questionId, String reason, String? note);

  Future<Result<CheckResult>> check({
    required String attemptId,
    required String questionId,
    required String answer,
    required int timeMs,
  });
}
