import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/errors/supabase_error_mapper.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Sales RPCs. Maps boundary exceptions to an [AppError] (A.3).
class SalesRemoteDataSource {
  SalesRemoteDataSource(this._rpc);

  final RpcCaller _rpc;

  /// `total` of the first `under_review` page: no dedicated count RPC (S3-4).
  Future<Result<int>> pendingCount() => _call(
    'list_payment_requests',
    const {'p_status': 'under_review', 'p_page': 1},
    _totalFromJson,
  );

  Future<Result<T>> _call<T>(
    String fn,
    Map<String, Object?> params,
    T Function(Object?) parse,
  ) async {
    try {
      return Success(parse(await _rpc(fn, params)));
    } on PostgrestException catch (e) {
      return Failure(mapPostgrestException(e));
    } on FormatException {
      return const Failure(AppError(ErrorCodes.internal));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }
}

int _totalFromJson(Object? json) {
  if (json case {'total': final int total} when total >= 0) return total;
  throw const FormatException('list_payment_requests: bad total');
}
