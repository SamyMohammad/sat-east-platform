import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/attempt_review/domain/entities/attempt_review.dart';
import 'package:sat_east_client/features/attempt_review/domain/repositories/attempt_review_repository.dart';
import 'package:sat_east_client/features/mock/domain/entities/mock_entities.dart';
import 'package:sat_east_client/features/mock/domain/entities/mock_report.dart';
import 'package:sat_east_client/features/mock/domain/repositories/mock_repository.dart';

/// Loads both module reviews of a finished mock and merges them into one
/// report. A use case because it joins two repositories (ADR-007 §5).
class LoadMockReport {
  const LoadMockReport(
    this._mock,
    this._reviews, {
    this._numberTimeout = const Duration(seconds: 3),
  });

  final MockRepository _mock;
  final AttemptReviewRepository _reviews;

  /// How long the title-only mock number may hold the report back.
  final Duration _numberTimeout;

  Future<Result<MockReport>> call(String groupId) async {
    final attempts = await _mock.moduleAttempts(groupId);
    final List<MockModuleAttempt> found;
    switch (attempts) {
      case Failure(:final error):
        return Failure(error);
      case Success(:final value):
        found = value;
    }
    final first = found.where((a) => a.moduleNo == 1).toList();
    final second = found.where((a) => a.moduleNo == 2).toList();
    if (found.length != 2 || first.length != 1 || second.length != 1) {
      return const Failure(AppError(ErrorCodes.internal));
    }
    final number = _mockNumber(
      groupId,
    ).timeout(_numberTimeout, onTimeout: () => null);
    final results = await Future.wait([
      _reviews.load(first.single.attemptId),
      _reviews.load(second.single.attemptId),
    ]);
    final reviews = <({int moduleNo, AttemptReview review})>[];
    for (final (index, result) in results.indexed) {
      switch (result) {
        case Failure(:final error):
          return Failure(error);
        case Success(:final value):
          reviews.add((moduleNo: index + 1, review: value));
      }
    }
    return Success(buildMockReport(reviews, mockNumber: await number));
  }

  /// Only names the report: a failed lookup leaves the title without it.
  Future<int?> _mockNumber(String groupId) async {
    final course = await _mock.satCourseId();
    if (course case Success(value: final courseId?)) {
      if (await _mock.hub(courseId) case Success(value: final hub)) {
        for (final form in hub.forms) {
          if (form.groupId == groupId) return form.k;
        }
      }
    }
    return null;
  }
}
