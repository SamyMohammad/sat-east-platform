import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_scope.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/core/window/windows_window.dart';
import 'package:sat_east_client/features/video/domain/entities/video_playback.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_cubit.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_state.dart';
import 'package:sat_east_client/features/video/presentation/widgets/keep_awake_while_playing.dart';

class _Cubit extends MockCubit<VideoPlayerState> implements VideoPlayerCubit {}

class _SecureCubit extends MockCubit<SecureScreenState>
    implements SecureScreenCubit {}

VideoPlayerReady _ready(EngineStatus status) => VideoPlayerReady(
  playback: HlsPlayback(
    hlsUrl: 'https://example.test/v.m3u8',
    expiresAt: DateTime.utc(2030),
    watermarkName: 'Sara Ali',
    watermarkShortId: 'ABCDEF',
    resumeS: 0,
    sessionId: 's',
  ),
  status: status,
  positionS: 0,
  durationS: 60,
  rate: 1,
  fullscreen: false,
  done: false,
  watermarkMoveS: 7,
);

void main() {
  const channel = MethodChannel('sat/window');
  late List<Object?> calls;
  late _Cubit cubit;
  late StreamController<VideoPlayerState> states;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.arguments);
          return null;
        });
    getIt.registerSingleton<WindowsWindow>(WindowsWindow());
    cubit = _Cubit();
    states = StreamController<VideoPlayerState>.broadcast(sync: true);
    whenListen(cubit, states.stream, initialState: const VideoPlayerLoading());
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await getIt.unregister<WindowsWindow>();
    await states.close();
  });

  Future<void> pump(WidgetTester tester, {SecureScreenCubit? secure}) {
    const child = KeepAwakeWhilePlaying(child: SizedBox());
    return tester.pumpWidget(
      BlocProvider<VideoPlayerCubit>.value(
        value: cubit,
        child: secure == null
            ? child
            : SecureScreenScope(cubit: secure, child: child),
      ),
    );
  }

  Future<void> show(WidgetTester tester, VideoPlayerState state) async {
    when(() => cubit.state).thenReturn(state);
    states.add(state);
    await tester.pump();
  }

  /// The platform override must be gone before the test body ends.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = null;
  }

  for (final (name, next) in <(String, VideoPlayerState)>[
    ('pause', _ready(EngineStatus.paused)),
    ('the end', _ready(EngineStatus.ended)),
    ('an error', const VideoPlayerError('network')),
  ]) {
    testWidgets('LRN-02: the screen may sleep again after $name', (
      tester,
    ) async {
      await pump(tester);
      expect(calls, isEmpty);

      await show(tester, _ready(EngineStatus.playing));
      await show(tester, next);

      expect(calls, [true, false]);
      await finish(tester);
    });
  }

  testWidgets('LRN-02: leaving the page while playing releases', (
    tester,
  ) async {
    await pump(tester);
    await show(tester, _ready(EngineStatus.playing));

    await finish(tester);

    expect(calls, [true, false]);
  });

  /// Walks the lifecycle through [states], one legal step at a time.
  Future<void> lifecycle(
    WidgetTester tester,
    List<AppLifecycleState> states,
  ) async {
    states.forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pump();
  }

  const hide = [
    AppLifecycleState.resumed,
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
  ];
  const reveal = [AppLifecycleState.inactive, AppLifecycleState.resumed];

  testWidgets('LRN-02: a hidden window lets the screen sleep until shown', (
    tester,
  ) async {
    await pump(tester);
    await show(tester, _ready(EngineStatus.playing));

    await lifecycle(tester, hide);
    expect(calls, [true, false]);

    await lifecycle(tester, reveal);
    expect(calls, [true, false, true]);

    await finish(tester);
    expect(calls, [true, false, true, false]);
  });

  testWidgets('LRN-02: a video starting in a hidden window stays asleep', (
    tester,
  ) async {
    await pump(tester);
    await lifecycle(tester, hide);

    await show(tester, _ready(EngineStatus.playing));
    expect(calls, isEmpty);

    await lifecycle(tester, reveal);
    expect(calls, [true]);
    await finish(tester);
  });

  testWidgets('LRN-02: a page opened in a hidden window stays asleep', (
    tester,
  ) async {
    await lifecycle(tester, hide);
    when(() => cubit.state).thenReturn(_ready(EngineStatus.playing));

    await pump(tester);
    // A hidden window draws no frames, so ask for the one that mounts it.
    tester.binding.scheduleForcedFrame();
    await tester.pump();
    expect(find.byType(KeepAwakeWhilePlaying), findsOneWidget);
    expect(calls, isEmpty);

    await lifecycle(tester, reveal);
    expect(calls, [true]);
    await finish(tester);
  });

  testWidgets('SEC-13: losing protection releases', (tester) async {
    final secure = _SecureCubit();
    final secureStates = StreamController<SecureScreenState>.broadcast(
      sync: true,
    );
    addTearDown(secureStates.close);
    whenListen(
      secure,
      secureStates.stream,
      initialState: const SecureScreenState(),
    );
    await pump(tester, secure: secure);
    await show(tester, _ready(EngineStatus.playing));

    const failed = SecureScreenState(
      enabled: true,
      protection: ProtectionStatus.failed,
    );
    when(() => secure.state).thenReturn(failed);
    secureStates.add(failed);
    await tester.pump();

    expect(calls, [true, false]);
    await finish(tester);
  });
}
