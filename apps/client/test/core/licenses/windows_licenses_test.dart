import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/licenses/windows_licenses.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';

class _MockReporter extends Mock implements ErrorReporter {}

/// Serves every asset except [missing].
class _Bundle extends CachingAssetBundle {
  _Bundle({this.missing});

  final String? missing;

  @override
  Future<ByteData> load(String key) async {
    if (key == missing) throw FlutterError('Unable to load asset: $key');
    return ByteData.sublistView(Uint8List.fromList('text of $key'.codeUnits));
  }
}

Future<List<(List<String>, String)>> _collect() async => [
  await for (final entry in LicenseRegistry.licenses)
    (
      entry.packages.toList(),
      entry.paragraphs.map((p) => p.text).join('\n'),
    ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockReporter reporter;

  setUpAll(() => registerFallbackValue(StackTrace.empty));

  setUp(() {
    LicenseRegistry.reset();
    reporter = _MockReporter();
    when(
      () => reporter.captureError(any(), any(), hint: any(named: 'hint')),
    ).thenAnswer((_) async {});
  });

  tearDown(LicenseRegistry.reset);

  test('SEC-13: the bundled notices and licence texts are listed', () async {
    registerWindowsLicenses(reporter: reporter);

    final entries = await _collect();

    String textOf(String package) => entries
        .where((e) => e.$1.contains(package))
        .map((e) => e.$2)
        .join('\n');
    expect(
      textOf('FFmpeg'),
      contains('e061d2c014da9bb10af4b13179a78c940ec5a70c'),
    );
    expect(textOf('FFmpeg'), contains('git-2026-12-13-e061d2c-avbuild'));
    expect(textOf('FFmpeg'), contains('GNU LESSER GENERAL PUBLIC LICENSE'));
    expect(textOf('libmdk'), contains('A key is already included'));
    expect(textOf('libass'), isEmpty);
  });

  test('SEC-13: nothing is loaded until the licences are read', () async {
    var loads = 0;
    final bundle = _CountingBundle(() => loads++);

    registerWindowsLicenses(reporter: reporter, bundle: bundle);
    await Future<void>.value();

    expect(loads, 0);
  });

  test(
    'SEC-13: a missing file is reported and the others are listed',
    () async {
      registerWindowsLicenses(
        reporter: reporter,
        bundle: _Bundle(missing: 'assets/licenses/ffmpeg-lgpl-2.1.txt'),
      );

      final entries = await _collect();

      expect(entries.map((e) => e.$2), [
        'text of assets/licenses/ffmpeg-notice.txt',
        'text of assets/licenses/libmdk.txt',
      ]);
      verify(
        () => reporter.captureError(any(), any(), hint: any(named: 'hint')),
      ).called(1);
    },
  );
}

class _CountingBundle extends _Bundle {
  _CountingBundle(this.onLoad);

  final VoidCallback onLoad;

  @override
  Future<ByteData> load(String key) {
    onLoad();
    return super.load(key);
  }
}
