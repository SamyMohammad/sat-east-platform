import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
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

  /// Drops the last request's error before the dialog opens again.
  void dismissError() {
    final current = state;
    if (current is! AccountDeletionLoaded ||
        current.busy ||
        current.error == null) {
      return;
    }
    emit(
      AccountDeletionLoaded(
        graceDays: current.graceDays,
        scheduledFor: current.scheduledFor,
      ),
    );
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
    switch (result) {
      case Success(:final value):
        emit(AccountDeletionLoaded(graceDays: days, scheduledFor: value));
      case Failure(:final error):
        await _settle(
          AccountDeletionLoaded(graceDays: days, error: error),
          wantScheduled: true,
        );
    }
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
    switch (result) {
      case Success():
        emit(AccountDeletionLoaded(graceDays: days));
      case Failure(:final error):
        await _settle(
          AccountDeletionLoaded(
            graceDays: days,
            scheduledFor: current.scheduledFor,
            error: error,
          ),
          wantScheduled: false,
        );
    }
  }

  /// A lost or failed response may hide a change the server made: ask once
  /// what the account's status is now. An unreadable status after a request
  /// leaves the outcome unknown; a failed cancel keeps its date.
  Future<void> _settle(
    AccountDeletionLoaded failed, {
    required bool wantScheduled,
  }) async {
    AccountDeletionState next = failed;
    final error = failed.error;
    if (error != null &&
        (error.code == ErrorCodes.network ||
            error.code == ErrorCodes.internal)) {
      final status = await _repository.status();
      if (isClosed) return;
      if (status case Success(:final value)) {
        final done = (value.scheduledFor != null) == wantScheduled;
        next = AccountDeletionLoaded(
          graceDays: value.graceDays,
          scheduledFor: value.scheduledFor,
          error: done ? null : error,
        );
      } else if (wantScheduled) {
        next = AccountDeletionLoadError(error);
      }
    }
    emit(next);
  }
}
