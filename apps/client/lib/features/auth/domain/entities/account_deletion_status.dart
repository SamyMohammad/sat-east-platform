import 'package:equatable/equatable.dart';

/// The caller's account deletion state (A5).
final class AccountDeletionStatus extends Equatable {
  const AccountDeletionStatus({required this.graceDays, this.scheduledFor});

  /// When the account will be deleted (UTC); null when nothing is scheduled.
  final DateTime? scheduledFor;

  /// Days between a request and the deletion (`settings`).
  final int graceDays;

  @override
  List<Object?> get props => [scheduledFor, graceDays];
}
