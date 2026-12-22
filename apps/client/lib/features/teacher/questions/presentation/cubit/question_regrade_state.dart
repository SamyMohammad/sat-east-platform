import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/questions/domain/entities/regrade.dart';

/// Why the regrade banner is showing a problem.
enum RegradeFailure {
  /// Reading the preview failed.
  preview,

  /// Regrading failed; the first call may still have succeeded.
  regrade,

  /// The question changed since the preview was read.
  changed,
}

sealed class QuestionRegradeState extends Equatable {
  const QuestionRegradeState();
  @override
  List<Object?> get props => const [];
}

/// Nothing to offer: new, unsaved, being edited, or no attempts to regrade.
final class RegradeHidden extends QuestionRegradeState {
  const RegradeHidden();
}

final class RegradeLoading extends QuestionRegradeState {
  const RegradeLoading();
}

final class RegradeReady extends QuestionRegradeState {
  const RegradeReady(this.preview);
  final RegradePreview preview;
  @override
  List<Object?> get props => [preview];
}

final class RegradeRunning extends QuestionRegradeState {
  const RegradeRunning(this.preview);
  final RegradePreview preview;
  @override
  List<Object?> get props => [preview];
}

final class RegradeDone extends QuestionRegradeState {
  const RegradeDone(this.result);
  final RegradeResult result;
  @override
  List<Object?> get props => [result];
}

final class RegradeFailed extends QuestionRegradeState {
  const RegradeFailed(this.failure, [this.error]);
  final RegradeFailure failure;
  final AppError? error;
  @override
  List<Object?> get props => [failure, error];
}
