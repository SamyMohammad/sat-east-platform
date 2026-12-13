import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/activation_codes_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/code_batches_state.dart';

class CodeBatchesCubit extends Cubit<CodeBatchesState> {
  CodeBatchesCubit(this._repository) : super(const CodeBatchesState());

  final ActivationCodesRepository _repository;
  int _generation = 0;

  /// First load of [page], with the loading state.
  Future<void> load({int page = 1}) => _request(page, silent: false);

  /// Re-reads the current page without a loading flash; a failure keeps the
  /// page on screen.
  Future<void> refresh() => _request(state.page, silent: true);

  /// Reloads after an error, with the loading state.
  Future<void> retry() => _request(state.page, silent: false);

  Future<void> nextPage() async {
    if (isClosed || state.phase != CodeBatchesPhase.loaded) return;
    if (!(state.data?.hasNext ?? false)) return;
    await _request(state.page + 1, silent: false);
  }

  Future<void> previousPage() async {
    if (isClosed || state.phase != CodeBatchesPhase.loaded) return;
    if (!(state.data?.hasPrevious ?? false)) return;
    await _request(state.page - 1, silent: false);
  }

  Future<void> _request(int page, {required bool silent}) async {
    if (isClosed) return;
    final generation = ++_generation;
    if (!silent) emit(CodeBatchesState(page: page));
    final result = await _repository.listBatches(page);
    // A newer request supersedes this one.
    if (isClosed || generation != _generation) return;
    switch (result) {
      case Success(:final value):
        emit(
          CodeBatchesState(
            phase: CodeBatchesPhase.loaded,
            page: value.page,
            data: value,
          ),
        );
      case Failure(:final error):
        if (silent && state.phase == CodeBatchesPhase.loaded) return;
        emit(
          CodeBatchesState(
            phase: CodeBatchesPhase.error,
            page: page,
            error: error,
          ),
        );
    }
  }
}
