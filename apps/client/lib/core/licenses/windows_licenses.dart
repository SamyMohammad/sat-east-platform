import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';

/// Notices for the native libraries in the Windows package (SEC-13). The files
/// are Windows-only assets (pubspec), so only the Windows build may call this.
const _notices = [
  ('FFmpeg', 'assets/licenses/ffmpeg-notice.txt'),
  ('FFmpeg', 'assets/licenses/ffmpeg-lgpl-2.1.txt'),
  ('libmdk', 'assets/licenses/libmdk.txt'),
];

/// Adds the notices to Flutter's licence page. Files are read only when the
/// page asks for them.
void registerWindowsLicenses({
  required ErrorReporter reporter,
  AssetBundle? bundle,
}) => LicenseRegistry.addLicense(() => _load(bundle ?? rootBundle, reporter));

Stream<LicenseEntry> _load(AssetBundle bundle, ErrorReporter reporter) async* {
  for (final (package, asset) in _notices) {
    final String text;
    try {
      text = await bundle.loadString(asset);
    } on Object catch (error, stack) {
      // An error in this stream would replace the whole licence page.
      unawaited(
        reporter.captureError(error, stack, hint: 'Load licence notice'),
      );
      continue;
    }
    yield LicenseEntryWithLineBreaks([package], text);
  }
}
