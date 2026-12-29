import 'package:sat_east_client/core/attempts/attempt_json.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/errors/supabase_error_mapper.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _malformed = AppError(ErrorCodes.internal, 'malformed rpc payload');

/// Home's own read of the mock hub. It must not import the mock feature,
/// which is a deferred library (ADR-011).
class HomeMockRemoteDataSource {
  HomeMockRemoteDataSource(this._rpc);

  final RpcCaller _rpc;

  /// The group id of the running mock, or null when none is running.
  Future<Result<String?>> activeGroup(String courseId) async {
    try {
      final raw = await _rpc('get_mock_hub', {'p_course_id': courseId});
      if (raw is! Map) return const Failure(_malformed);
      final active = attemptJsonRequired(
        raw.cast<String, Object?>(),
        'active_group',
      );
      if (active == null) return const Success(null);
      if (active is! String || active.trim().isEmpty) {
        return const Failure(_malformed);
      }
      return Success(active);
    } on PostgrestException catch (e) {
      return Failure(mapPostgrestException(e));
    } on FormatException {
      return const Failure(_malformed);
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }
}
