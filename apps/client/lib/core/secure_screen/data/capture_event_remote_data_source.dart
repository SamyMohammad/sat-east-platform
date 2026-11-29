import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/errors/supabase_error_mapper.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// `log_capture_event` accepts at most 200 characters of route.
const _maxRoute = 200;

class CaptureEventRemoteDataSource {
  CaptureEventRemoteDataSource(this._rpc, this._platform);

  final RpcCaller _rpc;
  final CapturePlatform _platform;

  Future<Result<void>> log(CaptureEvent event, {required String route}) async {
    try {
      await _rpc('log_capture_event', {
        'p_kind': event.kind.wire,
        'p_platform': _platform.wire,
        'p_route': _route(route),
      });
      return const Success(null);
    } on PostgrestException catch (e) {
      return Failure(mapPostgrestException(e));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  // The server column is nullable; blank means the route is unknown.
  String? _route(String route) {
    if (route.isEmpty) return null;
    return route.length > _maxRoute ? route.substring(0, _maxRoute) : route;
  }
}
