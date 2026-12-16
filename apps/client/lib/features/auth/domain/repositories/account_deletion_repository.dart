import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/auth/domain/entities/account_deletion_status.dart';

/// Self-service account deletion (A5): a request waits a grace period on the
/// server, then a daily job deletes the account.
abstract interface class AccountDeletionRepository {
  /// Whether a deletion is scheduled, and the grace period.
  Future<Result<AccountDeletionStatus>> status();

  /// Schedules the deletion after the server re-checks [password]; returns
  /// the date it will happen.
  Future<Result<DateTime>> request(String password);

  /// Cancels a scheduled deletion (no-op when none is scheduled).
  Future<Result<void>> cancel();
}
