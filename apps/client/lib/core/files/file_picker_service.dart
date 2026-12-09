import 'dart:typed_data';

import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/files/picked_file.dart';

// Web/stub implementations and deterministic test fakes share this boundary.
abstract interface class FilePickerService {
  Future<Result<PickedFile>> pickJson();
  Future<Result<PickedPdf>> pickPdf();

  /// JPEG, PNG or WebP; the type comes from the file's magic bytes.
  /// Anything else returns `invalid_file_type`.
  Future<Result<PickedImage>> pickImage();
}

class PickedPdf {
  const PickedPdf({required this.name, required this.bytes});
  final String name;
  final Uint8List bytes;
  int get size => bytes.length;
}

class PickedImage {
  const PickedImage({
    required this.name,
    required this.bytes,
    required this.mimeType,
  });
  final String name;
  final Uint8List bytes;
  final String mimeType;
  int get size => bytes.length;
}
