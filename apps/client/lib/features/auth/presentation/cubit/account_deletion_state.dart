import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';

sealed class AccountDeletionState extends Equatable {
  const AccountDeletionState();

  @override
  bool? get stringify => false;
}

final class AccountDeletionLoading extends AccountDeletionState {
  const AccountDeletionLoading();

  @override
  List<Object?> get props => const [];
}

/// The status could not be read; the section offers a retry.
final class AccountDeletionLoadError extends AccountDeletionState {
  const AccountDeletionLoadError(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}

final class AccountDeletionLoaded extends AccountDeletionState {
  const AccountDeletionLoaded({
    required this.graceDays,
    this.scheduledFor,
    this.busy = false,
    this.error,
  });

  /// When the account will be deleted; null when nothing is scheduled.
  final DateTime? scheduledFor;

  /// Days between a request and the deletion.
  final int graceDays;
  final bool busy;

  /// The last request or cancel failed with this error.
  final AppError? error;

  bool get isScheduled => scheduledFor != null;

  @override
  List<Object?> get props => [scheduledFor, graceDays, busy, error];
}
