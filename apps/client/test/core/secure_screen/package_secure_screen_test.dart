import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/secure_screen/data/package_secure_screen.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';

const _channel = MethodChannel('screen_protector');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<String> calls;
  late bool recordingAtStart;

  setUp(() {
    calls = [];
    recordingAtStart = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call.method);
          if (call.method == 'isRecording') return recordingAtStart;
          return true;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  Future<void> native(String method, [Object? arguments]) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          _channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(method, arguments),
          ),
          (_) {},
        );
  }

  test('SEC-03: Android enable sets FLAG_SECURE only', () async {
    await PackageSecureScreen(platform: CapturePlatform.android).enable();

    expect(calls, ['preventScreenshotOn']);
  });

  test('SEC-03: Android disable clears FLAG_SECURE', () async {
    final screen = PackageSecureScreen(platform: CapturePlatform.android);
    await screen.enable();
    await screen.disable();

    expect(calls, ['preventScreenshotOn', 'preventScreenshotOff']);
  });

  test('SEC-03: iOS enable adds secure layer, blur and listeners', () async {
    await PackageSecureScreen(platform: CapturePlatform.ios).enable();

    expect(calls, [
      'preventScreenshotOn',
      'protectDataLeakageWithBlur',
      'addListener',
      'isRecording',
    ]);
  });

  test('SEC-03: enable twice calls the plugin once', () async {
    final screen = PackageSecureScreen(platform: CapturePlatform.android);
    await screen.enable();
    await screen.enable();

    expect(calls, ['preventScreenshotOn']);
  });

  test('SEC-03: disable before enable does nothing', () async {
    await PackageSecureScreen(platform: CapturePlatform.ios).disable();

    expect(calls, isEmpty);
  });

  test('SEC-03: iOS disable removes everything it added', () async {
    final screen = PackageSecureScreen(platform: CapturePlatform.ios);
    await screen.enable();
    calls.clear();
    await screen.disable();

    expect(calls, [
      'removeListener',
      'protectDataLeakageWithBlurOff',
      'preventScreenshotOff',
    ]);
  });

  test('SEC-03: iOS screenshot becomes a screenshot event', () async {
    final screen = PackageSecureScreen(platform: CapturePlatform.ios);
    final events = <CaptureEvent>[];
    screen.captureEvents.listen(events.add);
    await screen.enable();

    await native('onScreenshot');

    expect(events, [const CaptureEvent(CaptureKind.screenshot)]);
  });

  test('SEC-03: iOS recording obscures once and reports once', () async {
    final screen = PackageSecureScreen(platform: CapturePlatform.ios);
    final events = <CaptureEvent>[];
    final obscured = <bool>[];
    screen.captureEvents.listen(events.add);
    screen.obscured.listen(obscured.add);
    await screen.enable();

    await native('onScreenRecord', true);
    await native('onScreenRecord', true);
    await native('onScreenRecord', false);

    expect(events, [const CaptureEvent(CaptureKind.recording)]);
    expect(obscured, [true, false]);
  });

  test('SEC-03: a recording already running at enable is reported', () async {
    recordingAtStart = true;
    final screen = PackageSecureScreen(platform: CapturePlatform.ios);
    final events = <CaptureEvent>[];
    screen.captureEvents.listen(events.add);

    await screen.enable();

    expect(events, [const CaptureEvent(CaptureKind.recording)]);
  });

  test('SEC-03: disable reveals content hidden by a recording', () async {
    final screen = PackageSecureScreen(platform: CapturePlatform.ios);
    final obscured = <bool>[];
    screen.obscured.listen(obscured.add);
    await screen.enable();
    await native('onScreenRecord', true);

    await screen.disable();

    expect(obscured, [true, false]);
  });

  test('SEC-03: native events after disable are ignored', () async {
    final screen = PackageSecureScreen(platform: CapturePlatform.ios);
    final events = <CaptureEvent>[];
    screen.captureEvents.listen(events.add);
    await screen.enable();
    await screen.disable();

    await native('onScreenshot');

    expect(events, isEmpty);
  });
}
