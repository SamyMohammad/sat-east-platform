import 'dart:typed_data';

import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/errors/supabase_error_mapper.dart';
import 'package:sat_east_client/core/supabase/edge_caller.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Notes calls. [_edge] reaches the `notes` Edge Function (docs/07 §1.2): the
/// only way a student gets a PDF, stamped with their identity. The `notes`
/// bucket itself is closed to students.
class NotesRemoteDataSource {
  NotesRemoteDataSource({required this._edge, required this._rpc});
  final EdgeCaller _edge;
  final RpcCaller _rpc;

  /// Whether the signed-in user may open [assetId] now (`notes_access`): the
  /// same rules and device check as the download, without the bytes. Anything
  /// but a bool is `internal`, so callers fall back to the download.
  Future<Result<bool>> canRead(String assetId) => _call(() async {
    final answer = await _rpc('notes_access', {'p_asset_id': assetId});
    if (answer is! bool) throw const FormatException('notes_access');
    return answer;
  });

  /// The stamped PDF. The function answers `application/octet-stream`, which
  /// the client returns as bytes; anything else, or no bytes, is `internal`.
  Future<Result<Uint8List>> download(String assetId) => _call(() async {
    final bytes = await _edge('file', {'asset_id': assetId});
    if (bytes is! Uint8List || bytes.isEmpty) {
      throw const FormatException('notes file');
    }
    return bytes;
  });

  Future<Result<void>> markOpened(String assetId) => _call(() async {
    final result = await _rpc('mark_notes_opened', {'p_asset_id': assetId});
    if (result is! Map<String, Object?> ||
        result['notes_opened_at'] is! String ||
        DateTime.tryParse(result['notes_opened_at']! as String) == null) {
      throw const FormatException('notes timestamp');
    }
  });

  Future<Result<T>> _call<T>(Future<T> Function() action) async {
    try {
      return Success(await action());
    } on FunctionException catch (e) {
      return Failure(mapFunctionException(e));
    } on PostgrestException catch (e) {
      return Failure(mapPostgrestException(e));
    } on AuthException catch (e) {
      return Failure(mapAuthException(e));
    } on FormatException {
      return const Failure(AppError(ErrorCodes.internal));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }
}
