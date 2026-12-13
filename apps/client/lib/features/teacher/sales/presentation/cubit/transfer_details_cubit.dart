import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/transfer_details.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/sales_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/transfer_details_state.dart';

/// Edits the InstaPay and wallet details students pay to (ADM-05).
class TransferDetailsCubit extends Cubit<TransferDetailsState> {
  TransferDetailsCubit(this._repository) : super(const TransferDetailsState());

  final SalesRepository _repository;

  Future<void> load() async {
    if (isClosed) return;
    final revision = state.revision + 1;
    emit(
      TransferDetailsState(revision: revision, savedCount: state.savedCount),
    );
    final result = await _repository.getPaymentSettings();
    if (isClosed) return;
    switch (result) {
      case Success(:final value):
        emit(
          TransferDetailsState(
            phase: TransferPhase.loaded,
            saved: value,
            draft: value,
            revision: revision,
            savedCount: state.savedCount,
          ),
        );
      case Failure(:final error):
        emit(
          TransferDetailsState(
            phase: TransferPhase.error,
            error: error,
            revision: revision,
            savedCount: state.savedCount,
          ),
        );
    }
  }

  void edit(TransferField field, String value) {
    if (isClosed || state.phase != TransferPhase.loaded || state.saving) return;
    emit(
      state.copyWith(
        draft: state.draft.withValue(field, value),
        clearSaveError: true,
      ),
    );
  }

  void discard() {
    if (isClosed || state.saving) return;
    emit(
      state.copyWith(
        draft: state.saved,
        clearSaveError: true,
        revision: state.revision + 1,
      ),
    );
  }

  Future<void> save() async {
    if (isClosed || !state.canSave) return;
    emit(state.copyWith(saving: true, clearSaveError: true));
    final result = await _repository.savePaymentSettings(state.draft.trimmed());
    if (isClosed) return;
    switch (result) {
      case Success(:final value):
        // The form keeps what the teacher sees unless trimming changed it.
        final changed = value != state.draft;
        emit(
          state.copyWith(
            saved: value,
            draft: value,
            saving: false,
            revision: changed ? state.revision + 1 : state.revision,
            savedCount: state.savedCount + 1,
          ),
        );
      case Failure(:final error):
        emit(state.copyWith(saving: false, saveError: error));
    }
  }
}
