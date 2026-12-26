import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/video/data/services/native_video_engine.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<bool> asked;
  late List<MethodCall> systemCalls;

  /// What the runner answers; null makes the call throw.
  // ignore: avoid_positional_boolean_parameters
  bool? Function(bool asked) answer = (asked) => asked;

  NativeVideoEngine build() => NativeVideoEngine(
    setWindowFullScreen: ({required enabled}) async {
      asked.add(enabled);
      final state = answer(enabled);
      if (state == null) throw PlatformException(code: 'window_error');
      return state;
    },
  );

  setUp(() {
    asked = [];
    systemCalls = [];
    answer = (asked) => asked;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          systemCalls.add(call);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  test(
    'SEC-13: Windows full screen goes through the runner, not SystemChrome',
    () async {
      final engine = build();
      expect(await engine.requestFullscreen(), isTrue);
      expect(await engine.exitFullscreen(), isFalse);
      expect(asked, [true, false]);
      expect(systemCalls, isEmpty);
      await engine.dispose();
    },
  );

  test('SEC-13: the answer is the state the runner reached', () async {
    final engine = build();
    answer = (_) => false;
    expect(await engine.requestFullscreen(), isFalse);
    // Not in full screen, so leaving it is a no-op on the engine side.
    await engine.dispose();
    expect(asked, [true]);
  });

  test('SEC-13: a runner error on entry means not full screen', () async {
    final engine = build();
    answer = (_) => null;
    expect(await engine.requestFullscreen(), isFalse);
    await engine.dispose();
    expect(asked, [true]);
  });

  test(
    'SEC-13: a runner error on exit keeps the state, so the UI stays honest',
    () async {
      final engine = build();
      await engine.requestFullscreen();
      answer = (_) => null;
      expect(await engine.exitFullscreen(), isTrue);
      answer = (asked) => asked;
      expect(await engine.exitFullscreen(), isFalse);
      await engine.dispose();
    },
  );

  test('SEC-13: a runner that stays in full screen on exit says so', () async {
    final engine = build();
    await engine.requestFullscreen();
    answer = (_) => true;
    expect(await engine.exitFullscreen(), isTrue);
    answer = (asked) => asked;
    await engine.dispose();
    expect(asked.last, isFalse);
  });

  test('SEC-13: dispose in full screen restores the window', () async {
    final engine = build();
    await engine.requestFullscreen();
    await engine.dispose();
    expect(asked, [true, false]);
    expect(systemCalls, isEmpty);
  });

  test(
    'SEC-13: dispose outside full screen does not touch the window',
    () async {
      final engine = build();
      await engine.dispose();
      expect(asked, isEmpty);
    },
  );

  test(
    'SEC-13: a throwing runner on dispose still closes the streams',
    () async {
      final engine = build();
      await engine.requestFullscreen();
      answer = (_) => null;
      await engine.dispose();
      await expectLater(engine.position, emitsDone);
      await expectLater(engine.status, emitsDone);
      await expectLater(engine.fatalErrors, emitsDone);
    },
  );

  test(
    'SEC-13: restoreWindow leaves full screen and is safe to repeat',
    () async {
      final engine = build();
      expect(engine, isA<WindowFullscreenVideoEngine>());
      await engine.requestFullscreen();
      await engine.restoreWindow();
      await engine.restoreWindow();
      expect(asked, [true, false]);
      await engine.dispose();
      expect(asked, [true, false]);
    },
  );

  test('SEC-13: restoreWindow does nothing without a window', () async {
    final engine = NativeVideoEngine();
    await engine.requestFullscreen();
    systemCalls.clear();
    await engine.restoreWindow();
    expect(systemCalls, isEmpty);
    await engine.dispose();
  });

  test(
    'LRN-02: phones still report full screen as on after a request',
    () async {
      final engine = NativeVideoEngine();
      expect(await engine.requestFullscreen(), isTrue);
      expect(await engine.exitFullscreen(), isFalse);
      await engine.dispose();
    },
  );
}
