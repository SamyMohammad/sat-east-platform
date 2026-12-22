import 'dart:async';
import 'dart:typed_data';

import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/features/notes/data/datasources/notes_cache.dart';
import 'package:sat_east_client/features/notes/data/datasources/notes_remote_data_source.dart';
import 'package:sat_east_client/features/notes/domain/repositories/notes_repository.dart';

/// Serves notes from the device [NotesCache] when `notes_access` still allows
/// the asset; otherwise downloads the stamped copy. Entries are keyed by asset
/// id (stable and unique). Without a cache or a signed-in user every open
/// downloads.
class NotesRepositoryImpl implements NotesRepository {
  NotesRepositoryImpl(
    this._remote, {
    this._cache,
    this._userId,
    this._reporter = const NoopErrorReporter(),
  });
  final NotesRemoteDataSource _remote;
  final NotesCache? _cache;
  final String? Function()? _userId;
  final ErrorReporter _reporter;

  @override
  Future<Result<Uint8List>> download(String assetId) async {
    final cache = _cache;
    final user = _userId?.call();
    if (cache == null || user == null || user.isEmpty) {
      return _remote.download(assetId);
    }
    final cached = await _bestEffort(
      () => cache.read(user, assetId),
      'Read notes cache',
    );
    if (cached != null) {
      switch (await _remote.canRead(assetId)) {
        case Success(value: true):
          return Success(cached);
        case Success(value: false):
          await _bestEffort(() => cache.remove(user, assetId), 'Evict notes');
          return const Failure(AppError(ErrorCodes.forbidden));
        // Transport or unknown failure: the download's own error path decides.
        case Failure(:final error)
            when error.code == ErrorCodes.network ||
                error.code == ErrorCodes.internal:
          break;
        case Failure(:final error):
          await _bestEffort(() => cache.remove(user, assetId), 'Evict notes');
          return Failure(error);
      }
    }
    final result = await _remote.download(assetId);
    // Same asset bytes never change, so a known entry is not rewritten.
    if (result case Success(:final value) when cached == null) {
      unawaited(
        _bestEffort(() => cache.put(user, assetId, value), 'Store notes cache'),
      );
    }
    // A refusal that is not a transport or limit problem must not leave the
    // copy readable (for example a revoked device).
    if (result case Failure(:final error)
        when cached != null &&
            error.code != ErrorCodes.network &&
            error.code != ErrorCodes.internal &&
            error.code != ErrorCodes.rateLimited) {
      await _bestEffort(() => cache.remove(user, assetId), 'Evict notes');
    }
    return result;
  }

  @override
  Future<Result<void>> markOpened(String assetId) =>
      _remote.markOpened(assetId);

  /// A cache failure never fails the open. Reports carry only a fixed hint:
  /// never the path, the user id or the bytes.
  Future<T?> _bestEffort<T>(Future<T> Function() action, String hint) async {
    try {
      return await action();
    } on Object catch (error, stack) {
      await _reporter.captureError(error, stack, hint: hint);
      return null;
    }
  }
}
