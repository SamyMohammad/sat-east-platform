import 'dart:async';
import 'dart:math';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_scope.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/video/surface_video_engine.dart';
import 'package:sat_east_client/features/video/domain/entities/video_playback.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_cubit.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_state.dart';
import 'package:sat_east_client/features/video/presentation/screens/video_player_screen.dart';
import 'package:sat_east_client/features/video/presentation/widgets/moving_watermark.dart';
import 'package:sat_east_client/features/video/presentation/widgets/native_video_surface.dart';
import 'package:video_player/video_player.dart';

class _SurfaceEngine extends Mock implements VideoEngine, SurfaceVideoEngine {
  @override
  final ValueListenable<VideoPlayerController?> surface = ValueNotifier(null);
}

class _Cubit extends MockCubit<VideoPlayerState> implements VideoPlayerCubit {}

class _SecureCubit extends MockCubit<SecureScreenState>
    implements SecureScreenCubit {}

void main() {
  testWidgets('SEC-01: fullscreen transition preserves the watermark', (
    tester,
  ) async {
    final cubit = _Cubit();
    final states = StreamController<VideoPlayerState>();
    final ready = VideoPlayerReady(
      playback: HlsPlayback(
        hlsUrl: 'https://example.test/master.m3u8',
        expiresAt: DateTime.utc(2026, 10, 26),
        watermarkName: 'Sara Ali',
        watermarkShortId: '3FA2C1',
        resumeS: 0,
        sessionId: null,
      ),
      status: EngineStatus.paused,
      positionS: 0,
      durationS: 600,
      rate: 1,
      fullscreen: false,
      done: false,
      watermarkMoveS: 7,
    );
    whenListen(cubit, states.stream, initialState: ready);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: BlocProvider<VideoPlayerCubit>.value(
          value: cubit,
          child: VideoPlayerView(
            topicId: 't',
            random: Random(1),
            surfaceBuilder: (_, _) => const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.pump();
    states.add(ready.copyWith(fullscreen: true));
    await tester.pump();
    await tester.pump();
    expect(find.byType(MovingWatermark), findsOneWidget);
    expect(find.text('Sara Ali \u00b7 3FA2C1'), findsOneWidget);
    states.add(ready);
    await tester.pump();
    await tester.pump();
    expect(find.byType(MovingWatermark), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await states.close();
  });
  testWidgets(
    'SEC-11: a superseded stream offers Play here, even from fullscreen',
    (
      tester,
    ) async {
      final cubit = _Cubit();
      final states = StreamController<VideoPlayerState>();
      final ready = VideoPlayerReady(
        playback: HlsPlayback(
          hlsUrl: 'https://example.test/master.m3u8',
          expiresAt: DateTime.utc(2026, 10, 26),
          watermarkName: 'Sara Ali',
          watermarkShortId: '3FA2C1',
          resumeS: 0,
          sessionId: '11111111-1111-4111-8111-111111111111',
        ),
        status: EngineStatus.playing,
        positionS: 0,
        durationS: 600,
        rate: 1,
        fullscreen: true,
        done: false,
        watermarkMoveS: 7,
      );
      whenListen(cubit, states.stream, initialState: ready);
      when(cubit.retry).thenAnswer((_) async {});
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: BlocProvider<VideoPlayerCubit>.value(
            value: cubit,
            child: VideoPlayerView(
              topicId: 't',
              random: Random(1),
              surfaceBuilder: (_, _) => const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pump();
      states.add(const VideoPlayerError('playback_superseded'));
      await tester.pump();
      await tester.pump();
      expect(
        find.text(
          'This video is playing somewhere else. '
          'Only one video can play at a time.',
        ),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Play here'), findsOneWidget);
      expect(find.byType(MovingWatermark), findsNothing);
      await tester.tap(find.text('Play here'));
      verify(cubit.retry).called(1);
      await tester.pumpWidget(const SizedBox.shrink());
      await states.close();
    },
  );
  group('SEC-13: Escape leaves full screen on Windows', () {
    Future<_Cubit> pump(
      WidgetTester tester, {
      required bool fullscreen,
    }) async {
      final cubit = _Cubit();
      whenListen(
        cubit,
        const Stream<VideoPlayerState>.empty(),
        initialState: VideoPlayerReady(
          playback: HlsPlayback(
            hlsUrl: 'https://example.test/master.m3u8',
            expiresAt: DateTime.utc(2026, 10, 26),
            watermarkName: 'Sara Ali',
            watermarkShortId: '3FA2C1',
            resumeS: 0,
            sessionId: null,
          ),
          status: EngineStatus.paused,
          positionS: 0,
          durationS: 600,
          rate: 1,
          fullscreen: fullscreen,
          done: false,
          watermarkMoveS: 7,
        ),
      );
      when(cubit.toggleFullscreen).thenAnswer((_) async {});
      when(cubit.togglePlay).thenAnswer((_) async {});
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: BlocProvider<VideoPlayerCubit>.value(
            value: cubit,
            child: VideoPlayerView(
              topicId: 't',
              random: Random(1),
              surfaceBuilder: (_, _) => const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pump();
      return cubit;
    }

    testWidgets(
      'Escape in full screen exits it',
      (tester) async {
        final cubit = await pump(tester, fullscreen: true);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        verify(cubit.toggleFullscreen).called(1);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets(
      'Escape still works after a click on the video',
      (
        tester,
      ) async {
        final cubit = await pump(tester, fullscreen: true);
        await tester.tapAt(tester.getCenter(find.byType(Scaffold).last));
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        verify(cubit.toggleFullscreen).called(1);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets(
      'Escape outside full screen does nothing',
      (tester) async {
        final cubit = await pump(tester, fullscreen: false);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        verifyNever(cubit.toggleFullscreen);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets(
      'other keys do nothing in full screen',
      (tester) async {
        final cubit = await pump(tester, fullscreen: true);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        verifyNever(cubit.toggleFullscreen);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets(
      'a held Escape sends one request, not one per repeat',
      (
        tester,
      ) async {
        final cubit = await pump(tester, fullscreen: true);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.escape);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.escape);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
        verify(cubit.toggleFullscreen).called(1);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets(
      'phones keep their behaviour: Escape does nothing',
      (
        tester,
      ) async {
        final cubit = await pump(tester, fullscreen: true);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        verifyNever(cubit.toggleFullscreen);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      'leaving the screen stops listening',
      (tester) async {
        final cubit = await pump(tester, fullscreen: true);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        verifyNever(cubit.toggleFullscreen);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  });
  for (final fullscreen in [false, true]) {
    testWidgets(
      'SEC-01: in fullscreen=$fullscreen state '
      'the watermark is still in the tree',
      (tester) async {
        final cubit = _Cubit();
        final playback = HlsPlayback(
          hlsUrl: 'https://example.test/master.m3u8',
          expiresAt: DateTime.utc(2026, 10, 26),
          watermarkName: 'Sara Ali',
          watermarkShortId: '3FA2C1',
          resumeS: 0,
          sessionId: null,
        );
        whenListen(
          cubit,
          const Stream<VideoPlayerState>.empty(),
          initialState: VideoPlayerReady(
            playback: playback,
            status: EngineStatus.paused,
            positionS: 0,
            durationS: 600,
            rate: 1,
            fullscreen: fullscreen,
            done: false,
            watermarkMoveS: 7,
          ),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: BlocProvider<VideoPlayerCubit>.value(
              value: cubit,
              child: VideoPlayerView(
                topicId: 't',
                random: Random(1),
                surfaceBuilder: (_, _) => const SizedBox.expand(),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(MovingWatermark), findsOneWidget);
        expect(find.text('Sara Ali \u00b7 3FA2C1'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  testWidgets(
    'SEC-01: a native engine surface is rendered with the watermark',
    (
      tester,
    ) async {
      final cubit = _Cubit();
      final playback = HlsPlayback(
        hlsUrl: 'https://example.test/master.m3u8',
        expiresAt: DateTime.utc(2026, 10, 26),
        watermarkName: 'Sara Ali',
        watermarkShortId: '3FA2C1',
        resumeS: 0,
        sessionId: null,
      );
      whenListen(
        cubit,
        const Stream<VideoPlayerState>.empty(),
        initialState: VideoPlayerReady(
          playback: playback,
          status: EngineStatus.paused,
          positionS: 0,
          durationS: 600,
          rate: 1,
          fullscreen: false,
          done: false,
          watermarkMoveS: 7,
        ),
      );
      when(() => cubit.engine).thenReturn(_SurfaceEngine());
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: BlocProvider<VideoPlayerCubit>.value(
            value: cubit,
            child: VideoPlayerView(topicId: 't', random: Random(1)),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(NativeVideoSurface), findsOneWidget);
      expect(find.byType(MovingWatermark), findsOneWidget);
      expect(find.byType(HtmlElementView), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('SEC-13: the player pauses while protection is unconfirmed', (
    tester,
  ) async {
    final cubit = _Cubit();
    final secure = _SecureCubit();
    final secureStates = StreamController<SecureScreenState>.broadcast(
      sync: true,
    );
    const pending = SecureScreenState(
      enabled: true,
      protection: ProtectionStatus.pending,
    );
    whenListen(
      cubit,
      const Stream<VideoPlayerState>.empty(),
      initialState: const VideoPlayerLoading(),
    );
    whenListen(secure, secureStates.stream, initialState: pending);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: SecureScreenScope(
          cubit: secure,
          child: BlocProvider<VideoPlayerCubit>.value(
            value: cubit,
            child: VideoPlayerView(
              topicId: 't',
              random: Random(1),
              surfaceBuilder: (_, _) => const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    verify(() => cubit.setContentHidden(hidden: true)).called(1);

    when(() => secure.state).thenReturn(
      const SecureScreenState(
        enabled: true,
        protection: ProtectionStatus.confirmed,
      ),
    );
    secureStates.add(
      const SecureScreenState(
        enabled: true,
        protection: ProtectionStatus.confirmed,
      ),
    );
    await tester.pump();

    verify(() => cubit.setContentHidden(hidden: false)).called(1);
    await tester.pumpWidget(const SizedBox.shrink());
    await secureStates.close();
  });
}
