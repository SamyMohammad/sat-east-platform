import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/window/windows_window.dart';

const _channel = MethodChannel('sat/window');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<MethodCall> calls;
  late Object? Function() reply;

  setUp(() {
    calls = [];
    reply = () => true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call);
          final value = reply();
          if (value is PlatformException) throw value;
          return value;
        });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  test('STUDY-11: Windows sends each keep-awake state to the runner', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    reply = () => null;
    final window = WindowsWindow();
    await window.setKeepAwake(enabled: true);
    await window.setKeepAwake(enabled: false);
    expect(calls.map((call) => call.method), ['setKeepAwake', 'setKeepAwake']);
    expect(calls.map((call) => call.arguments), [true, false]);
  });

  test('MCK-01: restore is sent to the Windows runner only', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    reply = () => null;
    await WindowsWindow().restore();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await WindowsWindow().restore();
    expect(calls.map((call) => call.method), ['restore']);
  });

  test('STUDY-11: Android keep-awake is a no-op', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await WindowsWindow().setKeepAwake(enabled: true);
    expect(calls, isEmpty);
  });

  test(
    'SEC-13: setFullScreen sends the requested state to the runner',
    () async {
      await WindowsWindow().setFullScreen(enabled: true);
      await WindowsWindow().setFullScreen(enabled: false);
      expect(calls.map((c) => c.method), everyElement('setFullScreen'));
      expect(calls.map((c) => c.arguments), [true, false]);
    },
  );

  test(
    'SEC-13: it returns the state the runner reports, not the request',
    () async {
      reply = () => false;
      expect(await WindowsWindow().setFullScreen(enabled: true), isFalse);
      reply = () => true;
      expect(await WindowsWindow().setFullScreen(enabled: false), isTrue);
    },
  );

  test(
    'SEC-13: a runner error is passed on, never turned into a state',
    () async {
      reply = () => PlatformException(code: 'window_error');
      await expectLater(
        WindowsWindow().setFullScreen(enabled: true),
        throwsA(isA<PlatformException>()),
      );
    },
  );

  test('SEC-13: an answer that is not a bool is an error', () async {
    reply = () => null;
    await expectLater(
      WindowsWindow().setFullScreen(enabled: true),
      throwsA(isA<WindowStateUnknown>()),
    );
  });

  test('SEC-13: a missing runner handler is an error', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    await expectLater(
      WindowsWindow().setFullScreen(enabled: true),
      throwsA(isA<MissingPluginException>()),
    );
  });
}
