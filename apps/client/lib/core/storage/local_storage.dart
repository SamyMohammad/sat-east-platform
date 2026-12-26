import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:path_provider/path_provider.dart';

/// Where on-device data lives (SEC-13, docs/05 §3).
///
/// Windows: the app support folder (`%APPDATA%`), not the user's Documents,
/// which `Hive.initFlutter()` would use. Other platforms keep Hive's default.
bool usesAppSupportFolder({
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
}) => _isWindowsApp(isWeb: isWeb, platform: platform);

/// Whether the notes PDF cache is opened. Not on Windows: cached files there
/// are easy to copy, so notes download on each open. The notes feature already
/// works without the cache (null boxes in `configureDependencies`).
bool usesNotesCache({
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
}) => !_isWindowsApp(isWeb: isWeb, platform: platform);

bool _isWindowsApp({required bool isWeb, TargetPlatform? platform}) =>
    !isWeb && (platform ?? defaultTargetPlatform) == TargetPlatform.windows;

/// Initialises Hive. The parameters are seams for tests; production passes
/// none of them.
Future<void> initLocalStorage({
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
  Future<String> Function() supportPath = _applicationSupportPath,
  void Function(String path)? initAt,
  Future<void> Function()? initDefault,
}) async {
  if (usesAppSupportFolder(isWeb: isWeb, platform: platform)) {
    (initAt ?? Hive.init)(await supportPath());
    return;
  }
  await (initDefault ?? Hive.initFlutter)();
}

Future<String> _applicationSupportPath() async =>
    (await getApplicationSupportDirectory()).path;
