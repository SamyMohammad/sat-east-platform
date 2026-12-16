import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/auth/domain/repositories/account_deletion_repository.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_deletion_state.dart';

class AccountDeletionCubit extends Cubit<AccountDeletionState> {
  AccountDeletionCubit(this._repository)
    : super(const AccountDeletionLoading());

  final AccountDeletionRepository _repository;

  Future<void> load() async {
    emit(const AccountDeletionLoading());
    final result = await _repository.status();
    if (isClosed) return;
    emit(switch (result) {
      Success(:final value) => AccountDeletionLoaded(
        graceDays: value.graceDays,
        scheduledFor: value.scheduledFor,
      ),
      Failure(:final error) => AccountDeletionLoadError(error),
    });
  }

  /// Schedules the deletion; an empty password is ignored.
  Future<void> request(String password) async {
    final current = state;
    if (current is! AccountDeletionLoaded ||
        current.busy ||
        current.isScheduled ||
        password.isEmpty) {
      return;
    }
    final days = current.graceDays;
    emit(AccountDeletionLoaded(graceDays: days, busy: true));
    final result = await _repository.request(password);
    if (isClosed) return;
    emit(switch (result) {
      Success(:final value) => AccountDeletionLoaded(
        graceDays: days,
        scheduledFor: value,
      ),
      Failure(:final error) => AccountDeletionLoaded(
        graceDays: days,
        error: error,
      ),
    });
  }

  Future<void> cancel() async {
    final current = state;
    if (current is! AccountDeletionLoaded ||
        current.busy ||
        !current.isScheduled) {
      return;
    }
    final days = current.graceDays;
    emit(
      AccountDeletionLoaded(
        graceDays: days,
        scheduledFor: current.scheduledFor,
        busy: true,
      ),
    );
    final result = await _repository.cancel();
    if (isClosed) return;
    emit(switch (result) {
      Success() => AccountDeletionLoaded(graceDays: days),
      Failure(:final error) => AccountDeletionLoaded(
        graceDays: days,
        scheduledFor: current.scheduledFor,
        error: error,
      ),
    });
  }
}
