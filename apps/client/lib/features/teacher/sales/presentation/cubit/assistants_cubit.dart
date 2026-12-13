import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/assistant.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/sales_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/assistants_state.dart';

/// Lists, adds and removes payment-review assistants (ADM-08).
class AssistantsCubit extends Cubit<AssistantsState> {
  AssistantsCubit(this._repository) : super(const AssistantsState());

  final SalesRepository _repository;

  Future<void> load() async {
    if (isClosed) return;
    emit(const AssistantsState());
    final result = await _repository.listAssistants();
    if (isClosed) return;
    switch (result) {
      case Success(:final value):
        emit(AssistantsState(phase: AssistantsPhase.loaded, assistants: value));
      case Failure(:final error):
        emit(AssistantsState(phase: AssistantsPhase.error, error: error));
    }
  }

  /// Gives the account with [email] the assistant role. Returns true when it
  /// was added, so the screen can clear the field.
  Future<bool> add(String email) async {
    if (isClosed || state.phase != AssistantsPhase.loaded || state.busy) {
      return false;
    }
    final trimmed = email.trim();
    if (!looksLikeEmail(trimmed)) {
      emit(state.copyWith(addError: const AppError(ErrorCodes.invalidInput)));
      return false;
    }
    emit(state.copyWith(adding: true, clearAddError: true));
    final result = await _repository.setAssistant(trimmed, enabled: true);
    if (isClosed) return false;
    switch (result) {
      case Success():
        emit(
          state.copyWith(
            adding: false,
            outcome: _outcome(AssistantOutcomeKind.added),
          ),
        );
        await _refreshSilently();
        return true;
      case Failure(:final error):
        emit(state.copyWith(adding: false, addError: error));
        return false;
    }
  }

  Future<void> remove(Assistant assistant) async {
    if (isClosed || state.phase != AssistantsPhase.loaded || state.busy) return;
    emit(state.copyWith(removingId: assistant.userId, clearAddError: true));
    final result = await _repository.setAssistant(
      assistant.email,
      enabled: false,
    );
    if (isClosed) return;
    switch (result) {
      case Success():
        emit(
          state.copyWith(
            assistants: [
              for (final a in state.assistants)
                if (a.userId != assistant.userId) a,
            ],
            clearRemoving: true,
            outcome: _outcome(AssistantOutcomeKind.removed),
          ),
        );
        await _refreshSilently();
      case Failure(:final error):
        emit(
          state.copyWith(
            clearRemoving: true,
            outcome: _outcome(AssistantOutcomeKind.removeFailed, error),
          ),
        );
    }
  }

  AssistantOutcome _outcome(AssistantOutcomeKind kind, [AppError? error]) =>
      AssistantOutcome(kind, (state.outcome?.serial ?? 0) + 1, error: error);

  /// Re-reads the list after a change; a failure keeps the local list.
  Future<void> _refreshSilently() async {
    final result = await _repository.listAssistants();
    if (isClosed) return;
    if (result case Success(:final value)) {
      emit(state.copyWith(assistants: value));
    }
  }
}
