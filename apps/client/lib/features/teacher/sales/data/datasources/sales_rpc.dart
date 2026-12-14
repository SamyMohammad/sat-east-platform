import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/errors/supabase_error_mapper.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Calls [fn], parses the payload and maps boundary exceptions to an
/// [AppError] (A.3). A malformed payload is `internal`. The payload and the
/// parameters are never logged: they can hold activation codes (S4-9).
Future<Result<T>> callSalesRpc<T>(
  RpcCaller rpc,
  String fn,
  Map<String, Object?> params,
  T Function(Object?) parse,
) async {
  try {
    return Success(parse(await rpc(fn, params)));
  } on PostgrestException catch (e) {
    return Failure(mapPostgrestException(e));
  } on FormatException {
    return const Failure(AppError(ErrorCodes.internal));
  } on Object catch (e) {
    return Failure(mapUnknownError(e));
  }
}
