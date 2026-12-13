import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/code_batch.dart';

enum CodeBatchesPhase { loading, loaded, error }

/// The Codes tab: one page of batches.
final class CodeBatchesState extends Equatable {
  const CodeBatchesState({
    this.phase = CodeBatchesPhase.loading,
    this.page = 1,
    this.data,
    this.error,
  });

  final CodeBatchesPhase phase;
  final int page;
  final CodeBatchesPage? data;
  final AppError? error;

  @override
  List<Object?> get props => [phase, page, data, error];
}
