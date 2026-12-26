import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/video/data/services/native_video_engine.dart';
import 'package:sat_east_client/features/video/data/services/video_engine_factory_native.dart';
import 'package:sat_east_client/features/video/data/services/video_engine_stub.dart'
    show VideoEngineStub;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<String> windowCalls;
  late List<String> systemCalls;
  late int silenced;
  void silence() => silenced++;

  setUp(() {
    silenced = 0;
    windowCalls = [];
    systemCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(const MethodChannel('sat/window'), (
        call,
      ) async {
        windowCalls.add('${call.method}:${call.arguments}');
        return call.arguments;
      })
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        systemCalls.add(call.method);
        return null;
      });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(const MethodChannel('sat/window'), null)
      ..setMockMethodCallHandler(SystemChannels.platform, null);
  });

  for (final provider in VideoProvider.values) {
    for (final os in ['android', 'ios']) {
      test('LRN-02: $os gets the native engine on the system chrome for '
          '$provider', () async {
        final engine = videoEngineForPlatform(
          provider,
          os,
          silenceNativeLogs: silence,
        );
        expect(engine, isA<NativeVideoEngine>());
        await engine.requestFullscreen();
        expect(systemCalls, contains('SystemChrome.setEnabledSystemUIMode'));
        expect(windowCalls, isEmpty);
        expect(silenced, 0);
        await engine.dispose();
      });
    }

    test('SEC-13: windows gets the native engine on the runner window for '
        '$provider', () async {
      final engine = videoEngineForPlatform(
        provider,
        'windows',
        silenceNativeLogs: silence,
      );
      expect(engine, isA<NativeVideoEngine>());
      expect(await engine.requestFullscreen(), isTrue);
      expect(windowCalls, ['setFullScreen:true']);
      expect(systemCalls, isEmpty);
      await engine.dispose();
      expect(windowCalls, ['setFullScreen:true', 'setFullScreen:false']);
    });

    test('SEC-13: windows silences the native player logs, which carry the '
        'playback url and its token, for $provider', () async {
      final engine = videoEngineForPlatform(
        provider,
        'windows',
        silenceNativeLogs: silence,
      );
      expect(silenced, 1);
      await engine.dispose();
    });

    for (final os in ['linux', 'macos', 'fuchsia']) {
      test('LRN-02: $os still gets the stub for $provider', () {
        expect(
          videoEngineForPlatform(
            provider,
            os,
            silenceNativeLogs: silence,
          ),
          isA<VideoEngineStub>(),
        );
      });
    }
  }
}
