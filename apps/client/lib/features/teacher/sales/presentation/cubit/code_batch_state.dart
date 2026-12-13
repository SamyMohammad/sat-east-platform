import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/code_batch.dart';

enum CodeBatchPhase { loading, loaded, notFound, error }

/// One batch page. [data] holds codes, so it is never printed (S4-9).
final class CodeBatchState extends Equatable {
  const CodeBatchState({
    this.phase = CodeBatchPhase.loading,
    this.data,
    this.error,
  });

  final CodeBatchPhase phase;
  final CodeBatchDetail? data;
  final AppError? error;

  @override
  List<Object?> get props => [phase, data, error];

  @override
  bool? get stringify => false;
}
