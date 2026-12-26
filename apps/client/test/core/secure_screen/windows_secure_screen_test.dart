import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/secure_screen/data/windows_secure_screen.dart';

const _channel = MethodChannel('sat/secure_screen');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<String> calls;
  late Object? Function(String method) reply;

  setUp(() {
    calls = [];
    reply = (_) => 0x11;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call.method);
          final value = reply(call.method);
          if (value is PlatformException) throw value;
          return value;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  test('SEC-03: enable asks the runner and records the read-back', () async {
    final screen = WindowsSecureScreen();

    await screen.enable();

    expect(calls, ['enable']);
    expect(screen.affinity, 0x11);
    expect(screen.isProtected, isTrue);
  });

  test('SEC-03: the monitor fallback (value 1) counts as protected', () async {
    reply = (_) => 1;
    final screen = WindowsSecureScreen();

    await screen.enable();

    expect(screen.affinity, 1);
    expect(screen.isProtected, isTrue);
  });

  test('SEC-03: a zero read-back on enable is an error', () async {
    reply = (_) => 0;
    final screen = WindowsSecureScreen();

    await expectLater(screen.enable(), throwsA(isA<SecureScreenUnavailable>()));
    expect(screen.affinity, 0);
    expect(screen.isProtected, isFalse);
  });

  test('SEC-03: a PlatformException on enable is not swallowed', () async {
    reply = (_) => PlatformException(code: 'affinity_unreadable');
    final screen = WindowsSecureScreen();

    await expectLater(screen.enable(), throwsA(isA<PlatformException>()));
    expect(screen.affinity, isNull);
    expect(screen.isProtected, isFalse);
  });

  test('SEC-03: a missing runner method on enable is an error', () async {
    reply = (_) => throw MissingPluginException();
    final screen = WindowsSecureScreen();

    await expectLater(screen.enable(), throwsA(isA<MissingPluginException>()));
    expect(screen.isProtected, isFalse);
  });

  test('SEC-03: disable asks the runner and reads back zero', () async {
    final screen = WindowsSecureScreen();
    await screen.enable();
    reply = (_) => 0;

    await screen.disable();

    expect(calls, ['enable', 'disable']);
    expect(screen.affinity, 0);
    expect(screen.isProtected, isFalse);
  });

  test('SEC-03: disable that leaves a flag in force is an error', () async {
    final screen = WindowsSecureScreen();

    await expectLater(
      screen.disable(),
      throwsA(isA<SecureScreenUnavailable>()),
    );
  });

  test('SEC-03: capture and obscured streams stay silent', () async {
    final screen = WindowsSecureScreen();
    final events = <Object>[];
    screen.captureEvents.listen(events.add);
    screen.obscured.listen(events.add);

    await screen.enable();
    await Future<void>.delayed(Duration.zero);

    expect(events, isEmpty);
  });

  test('SEC-13: Windows must confirm protection before content shows', () {
    expect(WindowsSecureScreen().requiresConfirmation, isTrue);
  });
}
