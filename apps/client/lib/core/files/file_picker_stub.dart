import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/files/file_picker_service.dart';
import 'package:sat_east_client/core/files/picked_file.dart';

FilePickerService createFilePicker() => StubFilePickerService();

class StubFilePickerService implements FilePickerService {
  @override
  Future<Result<PickedPdf>> pickPdf() async =>
      const Failure(AppError('unsupported'));

  @override
  Future<Result<PickedImage>> pickImage() async =>
      const Failure(AppError('unsupported'));

  @override
  Future<Result<PickedFile>> pickJson() async =>
      const Failure(AppError('unsupported'));
}
