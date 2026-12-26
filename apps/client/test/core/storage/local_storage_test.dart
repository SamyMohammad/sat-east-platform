import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/storage/local_storage.dart';

void main() {
  group('SEC-13: usesAppSupportFolder', () {
    test('is true on Windows', () {
      expect(
        usesAppSupportFolder(isWeb: false, platform: TargetPlatform.windows),
        isTrue,
      );
    });

    test('is false on Android, iOS, macOS and Linux', () {
      for (final platform in [
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.macOS,
        TargetPlatform.linux,
      ]) {
        expect(
          usesAppSupportFolder(isWeb: false, platform: platform),
          isFalse,
          reason: '$platform',
        );
      }
    });

    test('is false on web, whatever the platform reports', () {
      expect(
        usesAppSupportFolder(isWeb: true, platform: TargetPlatform.windows),
        isFalse,
      );
    });
  });

  group('SEC-13: usesNotesCache', () {
    test('is false on Windows: no notes files on disk', () {
      expect(
        usesNotesCache(isWeb: false, platform: TargetPlatform.windows),
        isFalse,
      );
    });

    test('is true on Android, iOS and web', () {
      expect(
        usesNotesCache(isWeb: false, platform: TargetPlatform.android),
        isTrue,
      );
      expect(
        usesNotesCache(isWeb: false, platform: TargetPlatform.iOS),
        isTrue,
      );
      expect(
        usesNotesCache(isWeb: true, platform: TargetPlatform.windows),
        isTrue,
      );
    });
  });

  group('SEC-13: initLocalStorage', () {
    test('Windows opens Hive in the app support folder', () async {
      final calls = <String>[];
      await initLocalStorage(
        isWeb: false,
        platform: TargetPlatform.windows,
        supportPath: () async => r'C:\Users\u\AppData\Roaming\App',
        initAt: (path) => calls.add('at:$path'),
        initDefault: () async => calls.add('default'),
      );
      expect(calls, [r'at:C:\Users\u\AppData\Roaming\App']);
    });

    test('Android keeps the default Hive location', () async {
      final calls = <String>[];
      await initLocalStorage(
        isWeb: false,
        platform: TargetPlatform.android,
        supportPath: () async {
          calls.add('support');
          return 'unused';
        },
        initAt: (path) => calls.add('at:$path'),
        initDefault: () async => calls.add('default'),
      );
      expect(calls, ['default']);
    });

    test('web keeps the default Hive location', () async {
      final calls = <String>[];
      await initLocalStorage(
        isWeb: true,
        platform: TargetPlatform.windows,
        supportPath: () async {
          calls.add('support');
          return 'unused';
        },
        initAt: (path) => calls.add('at:$path'),
        initDefault: () async => calls.add('default'),
      );
      expect(calls, ['default']);
    });
  });
}
