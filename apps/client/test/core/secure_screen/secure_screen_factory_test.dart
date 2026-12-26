import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/secure_screen/data/noop_secure_screen.dart';
import 'package:sat_east_client/core/secure_screen/data/package_secure_screen.dart';
import 'package:sat_east_client/core/secure_screen/data/secure_screen_factory.dart';
import 'package:sat_east_client/core/secure_screen/data/windows_secure_screen.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('SEC-13: Windows gets the runner implementation and must confirm', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;

    final screen = createSecureScreen();

    expect(screen, isA<WindowsSecureScreen>());
    expect(screen.requiresConfirmation, isTrue);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('SEC-13: $platform keeps best-effort protection', () {
      debugDefaultTargetPlatformOverride = platform;

      final screen = createSecureScreen();

      expect(screen, isA<PackageSecureScreen>());
      expect(screen.requiresConfirmation, isFalse);
    });
  }

  test('SEC-13: macOS has no protection and never blocks', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;

    final screen = createSecureScreen();

    expect(screen, isA<NoopSecureScreen>());
    expect(screen.requiresConfirmation, isFalse);
  });
}
