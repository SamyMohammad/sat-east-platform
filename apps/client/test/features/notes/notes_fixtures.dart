import 'dart:typed_data';

import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/features/notes/data/datasources/notes_cache.dart';
import 'package:sat_east_client/features/notes/domain/repositories/notes_repository.dart';

class FakeNotesRepository implements NotesRepository {
  Result<Uint8List> downloadResult = Success(Uint8List.fromList([1, 2, 3]));
  Result<void> markResult = const Success(null);
  Future<Result<Uint8List>>? pendingDownload;
  Future<Result<void>>? pendingMark;
  void Function()? onDownload;
  final List<String> downloads = [];
  final List<String> marks = [];
  @override
  Future<Result<Uint8List>> download(String assetId) {
    downloads.add(assetId);
    onDownload?.call();
    return pendingDownload ?? Future.value(downloadResult);
  }

  @override
  Future<Result<void>> markOpened(String assetId) {
    marks.add(assetId);
    return pendingMark ?? Future.value(markResult);
  }
}

class FakeNotesCache implements NotesCache {
  final entries = <String, Uint8List>{};
  final puts = <String>[];
  final removes = <String>[];
  bool failRead = false;
  bool failPut = false;

  @override
  int get totalBytes =>
      entries.values.fold(0, (sum, bytes) => sum + bytes.length);

  @override
  Future<Uint8List?> read(String userId, String assetId) async {
    if (failRead) throw const FileSystemLikeError();
    return entries['$userId:$assetId'];
  }

  @override
  Future<void> put(String userId, String assetId, Uint8List bytes) async {
    puts.add('$userId:$assetId');
    if (failPut) throw const FileSystemLikeError();
    entries['$userId:$assetId'] = bytes;
  }

  @override
  Future<void> remove(String userId, String assetId) async {
    removes.add('$userId:$assetId');
    entries.remove('$userId:$assetId');
  }

  @override
  Future<void> clear() async => entries.clear();
}

class FileSystemLikeError implements Exception {
  const FileSystemLikeError();
}

class RecordingReporter implements ErrorReporter {
  final hints = <String?>[];

  @override
  Future<void> captureError(
    Object error,
    StackTrace? stackTrace, {
    String? hint,
  }) async => hints.add(hint);

  @override
  Future<void> setUser(String userId) async {}

  @override
  Future<void> clearUser() async {}
}
