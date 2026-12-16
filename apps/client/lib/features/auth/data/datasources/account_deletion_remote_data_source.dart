import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/errors/supabase_error_mapper.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:sat_east_client/features/auth/domain/entities/account_deletion_status.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _malformed = AppError(ErrorCodes.internal, 'malformed rpc payload');

// Returned (`{ok:false}`) business errors; anything else is malformed.
const Set<String> _requestErrors = {
  ErrorCodes.wrongPassword,
  ErrorCodes.accountHasOpenPayment,
};

/// Account deletion RPCs (`get_my_account_deletion`,
/// `request_account_deletion`, `cancel_account_deletion`).
class AccountDeletionRemoteDataSource {
  AccountDeletionRemoteDataSource(this._rpc);

  final RpcCaller _rpc;

  Future<Result<AccountDeletionStatus>> status() =>
      _call('get_my_account_deletion', const {}, (raw) {
        if (raw is! Map) return null;
        final when = raw['scheduled_for'];
        final days = raw['grace_days'];
        if (days is! int || (when != null && when is! String)) return null;
        return Success(
          AccountDeletionStatus(
            graceDays: days,
            scheduledFor: when is String ? DateTime.parse(when).toUtc() : null,
          ),
        );
      });

  // The password goes only into the RPC body; it is never logged or kept.
  Future<Result<DateTime>> request(String password) => _call(
    'request_account_deletion',
    {'p_password': password},
    (raw) {
      if (raw is! Map) return null;
      if (raw['ok'] == true) {
        final value = raw['scheduled_for'];
        return value is String ? Success(DateTime.parse(value).toUtc()) : null;
      }
      final error = raw['error'];
      return _requestErrors.contains(error)
          ? Failure(AppError(error as String))
          : null;
    },
  );

  Future<Result<void>> cancel() => _call(
    'cancel_account_deletion',
    const {},
    (raw) => raw is Map && raw['ok'] == true ? const Success(null) : null,
  );

  /// Runs the RPC; [parse] returns null (or throws) on an unexpected shape.
  Future<Result<T>> _call<T>(
    String fn,
    Map<String, Object?> params,
    Result<T>? Function(Object? raw) parse,
  ) async {
    try {
      return parse(await _rpc(fn, params)) ?? const Failure(_malformed);
    } on PostgrestException catch (e) {
      return Failure(mapPostgrestException(e));
    } on FormatException {
      return const Failure(_malformed);
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }
}
