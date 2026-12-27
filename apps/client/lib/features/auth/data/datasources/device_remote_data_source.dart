import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/errors/supabase_error_mapper.dart';
import 'package:sat_east_client/core/supabase/edge_caller.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:sat_east_client/features/auth/data/models/device_model.dart';
import 'package:sat_east_client/features/auth/domain/entities/device_registration.dart';
import 'package:sat_east_client/features/auth/domain/entities/device_status.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_devices.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _malformed = AppError(ErrorCodes.internal, 'malformed rpc payload');

/// Device calls: registration through the `register-device` Edge Function
/// (App Check, then the service RPC; users cannot call it directly), and the
/// `list_my_devices`, `device_status` and `remove_device` RPCs.
class DeviceRemoteDataSource {
  DeviceRemoteDataSource(this._rpc, {required EdgeCaller edge})
    // Private field, named parameter: an initializing formal cannot do this.
    // ignore: prefer_initializing_formals
    : _edge = edge;

  final RpcCaller _rpc;
  final EdgeCaller _edge;

  Future<Result<MyDevices>> listMine({required String fingerprint}) => _call(
    'list_my_devices',
    {'p_fingerprint': fingerprint},
    _parseMyDevices,
  );

  Future<Result<DeviceRegistration>> register({
    required String fingerprint,
    required String platform,
    required String label,
  }) => _call(
    'register-device',
    {'fingerprint': fingerprint, 'platform': platform, 'label': label},
    _parseRegistration,
    caller: _edge,
  );

  Future<Result<DeviceStatus>> status({required String fingerprint}) => _call(
    'device_status',
    {'p_fingerprint': fingerprint},
    (raw) => switch (raw) {
      'active' => DeviceStatus.active,
      'revoked' => DeviceStatus.revoked,
      'unknown' => DeviceStatus.unknown,
      _ => null,
    },
  );

  Future<Result<int>> remove(String deviceId) => _call(
    'remove_device',
    {'p_device_id': deviceId},
    (raw) => raw is Map && raw['changes_left'] is int
        ? raw['changes_left'] as int
        : null,
  );

  /// Runs the RPC (or the Edge Function path with [caller]); [parse] returns
  /// null (or throws) on an unexpected shape.
  Future<Result<T>> _call<T>(
    String fn,
    Map<String, Object?> params,
    T? Function(Object? raw) parse, {
    EdgeCaller? caller,
  }) async {
    try {
      final parsed = parse(await (caller ?? _rpc)(fn, params));
      return parsed == null ? const Failure(_malformed) : Success(parsed);
    } on PostgrestException catch (e) {
      return Failure(mapPostgrestException(e));
    } on AuthRetryableFetchException catch (e) {
      // The expired token could not be refreshed: no connection.
      return Failure(mapAuthException(e));
    } on FunctionsFetchException catch (e) {
      // The request never reached the function.
      return Failure(
        switch (e.details) {
          final AuthException auth => mapAuthException(auth),
          _ => const AppError(ErrorCodes.network),
        },
      );
    } on FunctionException catch (e) {
      return Failure(mapFunctionException(e));
    } on FormatException {
      return const Failure(_malformed);
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  DeviceRegistration? _parseRegistration(Object? raw) {
    if (raw is! Map) return null;
    switch (raw['status']) {
      case 'ok':
        final id = raw['device_id'];
        return id is String ? DeviceAllowed(id) : null;
      case 'limit_reached':
        final changes = raw['changes_left'];
        final devices = raw['devices'];
        if (changes is! int || devices is! List) return null;
        return DeviceLimitReached(
          devices: [
            for (final d in devices)
              if (d is Map)
                DeviceModel.fromJson(d.cast<String, Object?>())
              else
                throw const FormatException('device not an object'),
          ],
          changesLeft: changes,
        );
      default:
        return null;
    }
  }

  MyDevices? _parseMyDevices(Object? raw) {
    if (raw is! Map) return null;
    final changes = raw['changes_left'];
    final devices = raw['devices'];
    if (changes is! int || changes < 0 || devices is! List) return null;
    return MyDevices(
      changesLeft: changes,
      devices: [
        for (final device in devices)
          if (device is Map &&
              device['is_current'] is bool &&
              device['created_at'] is String)
            DeviceModel.fromJson(device.cast<String, Object?>())
          else
            throw const FormatException('malformed account device'),
      ],
    );
  }
}
