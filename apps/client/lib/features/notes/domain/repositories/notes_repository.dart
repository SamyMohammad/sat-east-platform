import 'dart:typed_data';

import 'package:sat_east_client/core/errors/result.dart';

abstract interface class NotesRepository {
  /// The student's copy of the notes asset. Stamped with their identity by the
  /// server; a teacher gets the original.
  Future<Result<Uint8List>> download(String assetId);
  Future<Result<void>> markOpened(String assetId);
}
