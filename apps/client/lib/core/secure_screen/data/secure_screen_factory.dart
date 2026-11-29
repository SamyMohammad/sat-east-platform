import 'package:flutter/foundation.dart';
import 'package:sat_east_client/core/secure_screen/data/noop_secure_screen.dart';
import 'package:sat_east_client/core/secure_screen/data/package_secure_screen.dart';
import 'package:sat_east_client/core/secure_screen/data/web_secure_screen.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';
import 'package:sat_east_client/core/secure_screen/domain/secure_screen.dart';

/// Picks the implementation for the running platform. Desktop has none.
SecureScreen createSecureScreen() {
  if (kIsWeb) return createWebSecureScreen();
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => PackageSecureScreen(
      platform: CapturePlatform.android,
    ),
    TargetPlatform.iOS => PackageSecureScreen(platform: CapturePlatform.ios),
    _ => const NoopSecureScreen(),
  };
}
