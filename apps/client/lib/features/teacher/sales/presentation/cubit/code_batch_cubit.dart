import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/activation_codes_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/code_batch_state.dart';

class CodeBatchCubit extends Cubit<CodeBatchState> {
  CodeBatchCubit(this._repository) : super(const CodeBatchState());

  final ActivationCodesRepository _repository;
  int _generation = 0;
  String? _batchId;

  /// Reads batch [batchId] with the loading state.
  Future<void> load(String batchId) {
    _batchId = batchId;
    return _read(batchId, silent: false);
  }

  /// Re-reads the batch without a loading flash; a failure keeps the codes
  /// on screen.
  Future<void> refresh() {
    final id = _batchId;
    return id == null ? Future.value() : _read(id, silent: true);
  }

  Future<void> _read(String batchId, {required bool silent}) async {
    if (isClosed) return;
    final generation = ++_generation;
    if (!silent) emit(const CodeBatchState());
    final result = await _repository.getBatch(batchId);
    // A newer read supersedes this one.
    if (isClosed || generation != _generation) return;
    switch (result) {
      case Success(:final value):
        emit(CodeBatchState(phase: CodeBatchPhase.loaded, data: value));
      case Failure(:final error):
        if (silent && state.phase == CodeBatchPhase.loaded) return;
        // The server answers invalid_input for a batch that does not exist.
        emit(
          error.code == ErrorCodes.invalidInput
              ? const CodeBatchState(phase: CodeBatchPhase.notFound)
              : CodeBatchState(phase: CodeBatchPhase.error, error: error),
        );
    }
  }
}
