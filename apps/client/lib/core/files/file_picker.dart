import 'package:sat_east_client/core/files/file_picker_service.dart';
import 'package:sat_east_client/core/files/file_picker_stub.dart'
    if (dart.library.js_interop) 'package:sat_east_client/core/files/file_picker_web.dart'
    as platform;

FilePickerService createFilePicker() => platform.createFilePicker();
