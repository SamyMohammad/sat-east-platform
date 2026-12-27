// Each test drives one controller value change per line; cascades hurt that.
// ignore_for_file: cascade_invocations

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/video/surface_video_engine.dart';
import 'package:sat_east_client/features/video/data/services/native_video_engine.dart';
import 'package:sat_east_client/features/video/domain/entities/video_playback.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';
import 'package:sat_east_client/features/video/presentation/widgets/native_video_surface.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// Drives the real [VideoPlayerController] without a platform plugin.
class _FakePlatform extends VideoPlayerPlatform {
  final events = <int, StreamController<VideoEvent>>{};
  final calls = <String>[];
  final created = <DataSource>[];
  final positions = <int, Duration>{};
  int nextId = 0;
  bool initialize = true;
  Exception? createError;

  @override
  Future<void> init() async {}
  @override
  Future<void> dispose(int playerId) async => calls.add('dispose:$playerId');
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    if (createError case final error?) throw error;
    final id = nextId++;
    created.add(options.dataSource);
    final controller = StreamController<VideoEvent>();
    events[id] = controller;
    if (initialize) {
      controller.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 600),
          size: const Size(1920, 1080),
        ),
      );
    }
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => events[playerId]!.stream;
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setPreventsDisplaySleepDuringVideoPlayback(
    int playerId,
    bool prevents,
  ) async {}
  @override
  Future<void> play(int playerId) async => calls.add('play:$playerId');
  @override
  Future<void> pause(int playerId) async => calls.add('pause:$playerId');
  @override
  Future<void> seekTo(int playerId, Duration position) async {
    calls.add('seek:$playerId:${position.inMilliseconds}');
    positions[playerId] = position;
  }

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async =>
      calls.add('rate:$playerId:$speed');
  @override
  Future<void> setVolume(int playerId, double volume) async =>
      calls.add('volume:$playerId:$volume');
  @override
  Future<Duration> getPosition(int playerId) async =>
      positions[playerId] ?? Duration.zero;
  @override
  Widget buildView(int playerId) => const SizedBox(key: Key('platform-view'));
  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const SizedBox(key: Key('platform-view'));
}

HlsPlayback _playback({int resumeS = 0}) => HlsPlayback(
  hlsUrl: 'https://api.test/v/tok/master.m3u8',
  expiresAt: DateTime.utc(2030),
  watermarkName: 'Sara Ali',
  watermarkShortId: '3FA2C1',
  resumeS: resumeS,
  sessionId: null,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakePlatform platform;
  late List<VideoPlayerController> controllers;
  late NativeVideoEngine engine;
  late List<MethodCall> systemCalls;

  setUp(() {
    platform = _FakePlatform();
    VideoPlayerPlatform.instance = platform;
    controllers = [];
    systemCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          systemCalls.add(call);
          return null;
        });
    engine = NativeVideoEngine(
      controllerFactory: (uri) {
        final controller = VideoPlayerController.networkUrl(
          uri,
          formatHint: VideoFormat.hls,
        );
        controllers.add(controller);
        return controller;
      },
    );
  });

  tearDown(() async {
    await engine.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  test('SEC-01: native engine exposes a surface and a non-web viewType', () {
    expect(engine, isA<SurfaceVideoEngine>());
    expect(engine.surface.value, isNull);
    expect(engine.viewType, startsWith('native-video-'));
  });

  test(
    'LRN-02: attach loads the HLS url, seeks to resume, then paused',
    () async {
      final statuses = <EngineStatus>[];
      final sub = engine.status.listen(statuses.add);
      final result = await engine.attach(_playback(resumeS: 42));
      await pumpEventQueue();
      expect(result, isA<Success<void>>());
      expect(platform.created.single.uri, 'https://api.test/v/tok/master.m3u8');
      expect(platform.created.single.formatHint, VideoFormat.hls);
      expect(platform.calls, contains('seek:0:42000'));
      expect(engine.durationS, 600);
      expect(statuses, [EngineStatus.loading, EngineStatus.paused]);
      await sub.cancel();
    },
  );

  test('LRN-02: attach failure from the platform is a Failure', () async {
    platform.createError = PlatformException(code: 'boom');
    final result = await engine.attach(_playback());
    expect((result as Failure<void>).error.code, ErrorCodes.internal);
  });

  testWidgets('LRN-02: attach that never initializes fails after 20 seconds', (
    tester,
  ) async {
    platform.initialize = false;
    Result<void>? result;
    unawaited(engine.attach(_playback()).then((value) => result = value));
    await tester.pump(const Duration(seconds: 19));
    expect(result, isNull);
    await tester.pump(const Duration(seconds: 2));
    expect((result! as Failure<void>).error.code, ErrorCodes.internal);
  });

  test(
    'LRN-02: play, pause, seek clamp and rate reach the controller',
    () async {
      await engine.attach(_playback());
      engine
        ..play()
        ..setRate(1.5)
        ..setVolume(0.4)
        ..seek(9999)
        ..seek(-5)
        ..pause();
      await pumpEventQueue();
      expect(platform.calls, contains('play:0'));
      expect(platform.calls, contains('rate:0:1.5'));
      expect(platform.calls, contains('volume:0:0.4'));
      expect(platform.calls, contains('seek:0:600000'));
      expect(platform.calls, contains('seek:0:0'));
      expect(platform.calls, contains('pause:0'));
    },
  );

  test('LRN-02: statuses map playing, buffering, paused and ended', () async {
    await engine.attach(_playback());
    final statuses = <EngineStatus>[];
    final sub = engine.status.listen(statuses.add);
    final controller = controllers.single;
    controller.value = controller.value.copyWith(isPlaying: true);
    controller.value = controller.value.copyWith(isBuffering: true);
    controller.value = controller.value.copyWith(isBuffering: false);
    controller.value = controller.value.copyWith(isPlaying: false);
    controller.value = controller.value.copyWith(isCompleted: true);
    await pumpEventQueue();
    expect(statuses, [
      EngineStatus.playing,
      EngineStatus.buffering,
      EngineStatus.playing,
      EngineStatus.paused,
      EngineStatus.ended,
    ]);
    await sub.cancel();
  });

  test('LRN-02: positions are emitted only while playing and finite', () async {
    await engine.attach(_playback());
    final positions = <double>[];
    final sub = engine.position.listen(positions.add);
    final controller = controllers.single;
    controller.value = controller.value.copyWith(
      position: const Duration(seconds: 3),
    );
    controller.value = controller.value.copyWith(isPlaying: true);
    controller.value = controller.value.copyWith(
      position: const Duration(milliseconds: 4500),
    );
    await pumpEventQueue();
    expect(positions, [3.0, 4.5]);
    await sub.cancel();
  });

  test('SEC-01: a controller error after attach is a fatal error', () async {
    await engine.attach(_playback());
    final errors = <AppError>[];
    final sub = engine.fatalErrors.listen(errors.add);
    final controller = controllers.single;
    controller.value = controller.value.copyWith(errorDescription: 'decode');
    controller.value = controller.value.copyWith(errorDescription: 'again');
    await pumpEventQueue();
    expect(errors.map((e) => e.code), [ErrorCodes.internal]);
    await sub.cancel();
  });

  test('SEC-01: re-attach disposes the previous controller first', () async {
    await engine.attach(_playback());
    final second = await engine.attach(_playback(resumeS: 7));
    expect(second, isA<Success<void>>());
    expect(controllers, hasLength(2));
    await pumpEventQueue();
    expect(platform.calls, contains('dispose:0'));
    expect(platform.calls, contains('seek:1:7000'));
  });

  test('LRN-02: a stale attach superseded by a newer one is dropped', () async {
    final first = engine.attach(_playback());
    final second = engine.attach(_playback());
    expect(await first, isA<Failure<void>>());
    expect(await second, isA<Success<void>>());
  });

  test('SEC-01: dispose is idempotent and closes the streams', () async {
    await engine.attach(_playback());
    await engine.dispose();
    await engine.dispose();
    await expectLater(engine.position, emitsDone);
    await expectLater(engine.status, emitsDone);
    await expectLater(engine.fatalErrors, emitsDone);
    await pumpEventQueue();
    expect(platform.calls.where((c) => c == 'dispose:0'), hasLength(1));
    expect(await engine.attach(_playback()), isA<Failure<void>>());
  });

  test('LRN-02: fullscreen toggles immersive mode and orientation', () async {
    await engine.requestFullscreen();
    final enter = systemCalls.map((c) => c.method).toList();
    expect(enter, contains('SystemChrome.setEnabledSystemUIMode'));
    expect(enter, contains('SystemChrome.setPreferredOrientations'));
    systemCalls.clear();
    await engine.exitFullscreen();
    final exit = systemCalls.map((c) => c.method).toList();
    expect(exit, contains('SystemChrome.setEnabledSystemUIMode'));
    expect(exit, contains('SystemChrome.setPreferredOrientations'));
  });

  test(
    'LRN-02: buffering while paused stays paused so play() is reachable',
    () async {
      await engine.attach(_playback());
      final statuses = <EngineStatus>[];
      final sub = engine.status.listen(statuses.add);
      final controller = controllers.single;
      controller.value = controller.value.copyWith(isBuffering: true);
      await pumpEventQueue();
      expect(statuses, isEmpty);
      controller.value = controller.value.copyWith(isPlaying: true);
      await pumpEventQueue();
      expect(statuses, [EngineStatus.buffering]);
      await sub.cancel();
    },
  );

  test(
    'SEC-01: dispose during fullscreen restores UI mode and orientation',
    () async {
      await engine.requestFullscreen();
      systemCalls.clear();
      await engine.dispose();
      final methods = systemCalls.map((c) => c.method).toList();
      expect(methods, contains('SystemChrome.setEnabledSystemUIMode'));
      expect(methods, contains('SystemChrome.setPreferredOrientations'));
    },
  );

  test(
    'SEC-01: dispose outside fullscreen leaves the system UI alone',
    () async {
      await engine.dispose();
      expect(systemCalls, isEmpty);
    },
  );

  test(
    'LRN-02: a throwing controller factory is a Failure, not a crash',
    () async {
      final broken = NativeVideoEngine(
        controllerFactory: (_) => throw StateError('bad'),
      );
      final result = await broken.attach(_playback());
      expect((result as Failure<void>).error.code, ErrorCodes.internal);
      await broken.dispose();
    },
  );

  test('LRN-02: an invalid url is a Failure, not a crash', () async {
    final result = await engine.attach(
      HlsPlayback(
        hlsUrl: 'http://[bad',
        expiresAt: DateTime.utc(2030),
        watermarkName: 'Sara Ali',
        watermarkShortId: '3FA2C1',
        resumeS: 0,
        sessionId: null,
      ),
    );
    expect((result as Failure<void>).error.code, ErrorCodes.internal);
  });

  test('LRN-02: resume at zero does not seek', () async {
    await engine.attach(_playback());
    expect(platform.calls.where((c) => c.startsWith('seek:')), isEmpty);
  });

  testWidgets('SEC-01: surface shows the platform view once attached', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NativeVideoSurface(source: engine.surface),
      ),
    );
    expect(find.byKey(const Key('platform-view')), findsNothing);
    await tester.runAsync(() => engine.attach(_playback()));
    await tester.pump();
    expect(find.byType(VideoPlayer), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
