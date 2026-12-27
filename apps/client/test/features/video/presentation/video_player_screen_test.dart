import 'dart:async';
import 'dart:math';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_scope.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/video/surface_video_engine.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';
import 'package:sat_east_client/features/video/domain/entities/video_playback.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_lesson_cubit.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_cubit.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_state.dart';
import 'package:sat_east_client/features/video/presentation/screens/video_player_screen.dart';
import 'package:sat_east_client/features/video/presentation/video_copy.dart';
import 'package:sat_east_client/features/video/presentation/widgets/moving_watermark.dart';
import 'package:sat_east_client/features/video/presentation/widgets/native_video_surface.dart';
import 'package:sat_east_client/features/video/presentation/widgets/player_keys.dart';
import 'package:sat_east_client/features/video/presentation/widgets/video_controls.dart';
import 'package:sat_east_client/shared/widgets/protected_content.dart';
import 'package:video_player/video_player.dart';

class _SurfaceEngine extends Mock implements VideoEngine, SurfaceVideoEngine {
  @override
  final ValueListenable<VideoPlayerController?> surface = ValueNotifier(null);
}

class _Cubit extends MockCubit<VideoPlayerState> implements VideoPlayerCubit {}

class _SecureCubit extends MockCubit<SecureScreenState>
    implements SecureScreenCubit {}

class _Lesson extends MockCubit<TopicDetail?> implements VideoLessonCubit {}

TopicDetail _topic({
  bool watched = false,
  List<TopicNote> notes = const [],
  bool staffPreview = false,
}) => TopicDetail(
  id: 't',
  title: 'Linear equations',
  sortLabel: '1.1',
  status: TopicStatus.open,
  practiceCount: 0,
  practiceMin: 10,
  quiz: const QuizAvailable(),
  staffPreview: staffPreview,
  notes: notes,
  notesDone: notes.isEmpty,
  videos: [
    TopicVideo(
      assetId: 'v',
      title: 'Intro',
      durationS: 600,
      provider: VideoProvider.r2Hls,
      pct: watched ? 90 : 0,
      lastPositionS: 0,
      done: watched,
    ),
  ],
  videoDone: watched,
);

VideoPlayerReady _ready({
  EngineStatus status = EngineStatus.paused,
  bool fullscreen = false,
  bool done = false,
  bool saveFailed = false,
}) => VideoPlayerReady(
  playback: HlsPlayback(
    hlsUrl: 'https://example.test/master.m3u8',
    expiresAt: DateTime.utc(2026, 10, 26),
    watermarkName: 'Sara Ali',
    watermarkShortId: '3FA2C1',
    resumeS: 0,
    sessionId: null,
  ),
  status: status,
  positionS: 0,
  durationS: 600,
  rate: 1,
  fullscreen: fullscreen,
  done: done,
  watermarkMoveS: 7,
  saveFailed: saveFailed,
);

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
        // A single click waits out the double-click window.
        await tester.pump(kDoubleTapTimeout);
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
  const confirmed = SecureScreenState(
    enabled: true,
    protection: ProtectionStatus.confirmed,
  );
  for (final (name, state, blocked) in const [
    (
      'protection is unconfirmed',
      SecureScreenState(enabled: true, protection: ProtectionStatus.failed),
      true,
    ),
    (
      'content is hidden',
      SecureScreenState(enabled: true, obscured: true),
      true,
    ),
    ('protection is confirmed', confirmed, false),
  ]) {
    testWidgets(
      'SEC-13: controls and keys ${blocked ? 'stop' : 'work'} when $name',
      (tester) async {
        final cubit = _Cubit();
        final secure = _SecureCubit();
        whenListen(
          cubit,
          const Stream<VideoPlayerState>.empty(),
          initialState: _ready(),
        );
        when(cubit.toggleFullscreen).thenAnswer((_) async {});
        when(cubit.togglePlay).thenAnswer((_) async {});
        whenListen(
          secure,
          const Stream<SecureScreenState>.empty(),
          initialState: state,
        );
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

        await tester.tap(
          find.byTooltip(VideoCopy.mute),
          warnIfMissed: false,
        );
        tester
            .widget<PlayerKeys>(find.byType(PlayerKeys))
            .focusNode
            .requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);

        if (blocked) {
          verifyNever(cubit.toggleMute);
          verifyNever(() => cubit.seek(any()));
          verifyNever(cubit.toggleFullscreen);
          verifyNever(cubit.togglePlay);
        } else {
          verify(cubit.toggleMute).called(2);
          verify(() => cubit.seek(any())).called(1);
          verify(cubit.toggleFullscreen).called(1);
          verify(cubit.togglePlay).called(1);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  group('LRN-02: the player page', () {
    late _Cubit cubit;
    late StreamController<VideoPlayerState> states;

    Future<void> pump(
      WidgetTester tester,
      VideoPlayerState initial, {
      VideoLessonCubit? lesson,
      double width = 800,
    }) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      cubit = _Cubit();
      states = StreamController<VideoPlayerState>();
      addTearDown(states.close);
      whenListen(cubit, states.stream, initialState: initial);
      when(cubit.togglePlay).thenAnswer((_) async {});
      when(cubit.toggleFullscreen).thenAnswer((_) async {});
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: BlocProvider<VideoPlayerCubit>.value(
            value: cubit,
            child: VideoPlayerView(
              topicId: 't',
              assetId: 'v',
              lesson: lesson,
              random: Random(1),
              surfaceBuilder: (_, _) =>
                  const SizedBox.expand(key: ValueKey('surface')),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    _Lesson lessonWith(TopicDetail? topic) {
      final lesson = _Lesson();
      whenListen(
        lesson,
        const Stream<TopicDetail?>.empty(),
        initialState: topic,
      );
      when(() => lesson.load(any())).thenAnswer((_) async {});
      return lesson;
    }

    Future<void> show(WidgetTester tester, VideoPlayerState state) async {
      states.add(state);
      await tester.pump();
      await tester.pump();
    }

    Offset picture(WidgetTester tester) =>
        tester.getCenter(find.byKey(const ValueKey('surface')));

    bool controlsShown(WidgetTester tester) =>
        tester
            .widget<AnimatedOpacity>(
              find.ancestor(
                of: find.byType(VideoControls),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity ==
        1;

    testWidgets('titles the page with the topic name', (tester) async {
      await pump(tester, _ready(), lesson: lessonWith(_topic()));
      expect(find.text('Linear equations'), findsOneWidget);
      expect(find.text('Watched'), findsNothing);
    });

    testWidgets('keeps "Video" while the topic is unknown', (tester) async {
      await pump(tester, _ready(), lesson: lessonWith(null));
      expect(find.text('Video'), findsOneWidget);
    });

    testWidgets('marks an already watched video', (tester) async {
      await pump(tester, _ready(), lesson: lessonWith(_topic(watched: true)));
      expect(find.text('Watched'), findsOneWidget);
    });

    testWidgets('marks it once the server counts it and reloads', (
      tester,
    ) async {
      final lesson = lessonWith(_topic());
      await pump(tester, _ready(), lesson: lesson);
      await show(tester, _ready(done: true));
      expect(find.text('Watched'), findsOneWidget);
      verify(() => lesson.load('t')).called(1);
    });

    for (final width in [360.0, 1280.0]) {
      testWidgets('offers the next step at the end at $width', (tester) async {
        const note = TopicNote(assetId: 'n', title: 'Notes');
        await pump(
          tester,
          _ready(status: EngineStatus.ended),
          lesson: lessonWith(_topic(watched: true, notes: const [note])),
          width: width,
        );
        expect(find.text('Read the notes'), findsOneWidget);
        await tester.tap(find.text('Watch again'));
        verify(cubit.replay).called(1);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('offers Back to topic when the next step is unknown', (
      tester,
    ) async {
      await pump(tester, _ready(status: EngineStatus.ended));
      expect(find.text('Back to topic'), findsOneWidget);
    });

    testWidgets('says when progress is not being saved', (tester) async {
      await pump(tester, _ready());
      expect(find.text('Progress not saved. Retrying\u2026'), findsNothing);
      await show(tester, _ready(saveFailed: true));
      expect(find.text('Progress not saved. Retrying\u2026'), findsOneWidget);
      await show(tester, _ready());
      expect(find.text('Progress not saved. Retrying\u2026'), findsNothing);
    });

    testWidgets('a click plays, after the double-click window', (tester) async {
      await pump(tester, _ready());
      await tester.tapAt(picture(tester), kind: PointerDeviceKind.mouse);
      verifyNever(cubit.togglePlay);
      await tester.pump(kDoubleTapTimeout);
      verify(cubit.togglePlay).called(1);
    });

    testWidgets('a double-click is full screen only', (tester) async {
      await pump(tester, _ready());
      await tester.tapAt(picture(tester), kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(picture(tester), kind: PointerDeviceKind.mouse);
      await tester.pump(kDoubleTapTimeout);
      verify(cubit.toggleFullscreen).called(1);
      verifyNever(cubit.togglePlay);
    });

    testWidgets('F works before and after full screen', (tester) async {
      await pump(tester, _ready());
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await show(tester, _ready(fullscreen: true));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await show(tester, _ready());
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      verify(cubit.toggleFullscreen).called(3);
    });

    testWidgets('full screen fades the controls while playing', (tester) async {
      await pump(
        tester,
        _ready(status: EngineStatus.playing, fullscreen: true),
      );
      await tester.pump();
      expect(controlsShown(tester), isTrue);
      await tester.pump(const Duration(seconds: 3));
      expect(controlsShown(tester), isFalse);
      expect(find.byType(MovingWatermark), findsOneWidget);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: picture(tester));
      await mouse.moveBy(const Offset(5, 5));
      await tester.pump();
      expect(controlsShown(tester), isTrue);

      await tester.pump(const Duration(seconds: 3));
      await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(controlsShown(tester), isTrue);

      await tester.pump(const Duration(seconds: 3));
      await show(tester, _ready(fullscreen: true));
      expect(controlsShown(tester), isTrue);
      await tester.pump(const Duration(seconds: 5));
      expect(controlsShown(tester), isTrue);
      await mouse.removePointer();
    }, semanticsEnabled: false);

    testWidgets('an open menu keeps the controls up', (tester) async {
      await pump(
        tester,
        _ready(status: EngineStatus.playing, fullscreen: true),
      );
      await tester.tap(find.text('1\u00d7'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      expect(controlsShown(tester), isTrue);
      // The menu opened above the full screen overlay, so it can be used.
      await tester.tap(find.text('2\u00d7'));
      await tester.pumpAndSettle();
      verify(() => cubit.setRate(2)).called(1);
      await tester.pump(const Duration(seconds: 3));
      expect(controlsShown(tester), isFalse);
    }, semanticsEnabled: false);

    testWidgets('a focused control keeps the controls up', (tester) async {
      await pump(
        tester,
        _ready(status: EngineStatus.playing, fullscreen: true),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(controlsShown(tester), isTrue);
    }, semanticsEnabled: false);

    testWidgets('a mouse seek does not pin the controls', (tester) async {
      await pump(
        tester,
        _ready(status: EngineStatus.playing, fullscreen: true),
      );
      await tester.pump();
      await tester.tap(
        find.byType(Slider).first,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(controlsShown(tester), isFalse);
    }, semanticsEnabled: false);

    testWidgets('a touch on hidden controls only brings them back', (
      tester,
    ) async {
      await pump(
        tester,
        _ready(status: EngineStatus.playing, fullscreen: true),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.tapAt(picture(tester));
      await tester.pump(kDoubleTapTimeout);
      expect(controlsShown(tester), isTrue);
      verifyNever(cubit.togglePlay);
      await tester.tapAt(picture(tester));
      await tester.pump(kDoubleTapTimeout);
      verify(cubit.togglePlay).called(1);
    }, semanticsEnabled: false);

    Future<void> playingFullscreen(WidgetTester tester) => pump(
      tester,
      _ready(status: EngineStatus.playing, fullscreen: true),
    );

    testWidgets('controls never fade while semantics are on', (tester) async {
      await playingFullscreen(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(controlsShown(tester), isTrue);
    });

    testWidgets('controls never fade with accessible navigation', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await playingFullscreen(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(controlsShown(tester), isTrue);
    }, semanticsEnabled: false);

    testWidgets('turning semantics on brings faded controls back', (
      tester,
    ) async {
      await playingFullscreen(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(controlsShown(tester), isFalse);
      final semantics = tester.ensureSemantics();
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(controlsShown(tester), isTrue);
      semantics.dispose();
    }, semanticsEnabled: false);

    for (final fullscreen in [false, true]) {
      testWidgets(
        'the picture tap is labelled Play or Pause (fullscreen: $fullscreen)',
        (tester) async {
          await pump(tester, _ready(fullscreen: fullscreen));
          await tester.pump();
          expect(find.bySemanticsLabel('Play'), findsOneWidget);
          expect(
            tester.getSemantics(find.bySemanticsLabel('Play')),
            isSemantics(label: 'Play', hasTapAction: true),
          );
          await show(
            tester,
            _ready(status: EngineStatus.playing, fullscreen: fullscreen),
          );
          expect(find.bySemanticsLabel('Pause'), findsOneWidget);
        },
      );
    }

    testWidgets(
      'Escape with the speed menu open only closes the menu',
      (tester) async {
        await pump(tester, _ready(fullscreen: true));
        await tester.tap(find.text('1\u00d7'));
        await tester.pumpAndSettle();

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        expect(find.text('2\u00d7'), findsNothing);
        verifyNever(cubit.toggleFullscreen);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        verify(cubit.toggleFullscreen).called(1);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets('a held seek drag keeps the controls up', (tester) async {
      await playingFullscreen(tester);
      final drag = await tester.startGesture(
        tester.getCenter(find.byType(Slider).first),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(40, 0));
      await tester.pump(const Duration(seconds: 5));
      expect(controlsShown(tester), isTrue);

      await drag.up();
      await tester.pump(const Duration(seconds: 3));
      expect(controlsShown(tester), isFalse);
    }, semanticsEnabled: false);

    for (final (name, state) in [
      ('windowed', _ready()),
      ('windowed, ended', _ready(status: EngineStatus.ended)),
      ('windowed, save failed', _ready(saveFailed: true)),
      ('full screen', _ready(fullscreen: true)),
      (
        'full screen, ended',
        _ready(status: EngineStatus.ended, fullscreen: true),
      ),
      ('full screen, save failed', _ready(saveFailed: true, fullscreen: true)),
    ]) {
      testWidgets('SEC-13: the watermark is painted last, $name', (
        tester,
      ) async {
        await pump(tester, state);
        await tester.pump();
        final stack = tester.widget<Stack>(
          find
              .ancestor(
                of: find.byType(MovingWatermark),
                matching: find.byType(Stack),
              )
              .first,
        );
        expect(stack.children.last, isA<MovingWatermark>());
        expect(
          find.ancestor(
            of: find.byWidget(stack),
            matching: find.byType(ProtectedContent),
          ),
          findsOneWidget,
        );
      });
    }
  });
  group('ENT-12: a video a rule keeps closed', () {
    const cases = {
      'topic_locked': "Pass the previous topic's quiz to open this video.",
      'access_expired': LearningCopy.expiredBody,
      'not_enrolled':
          'Ask your teacher to enroll you in this course to open this video.',
      'forbidden': 'Ask your teacher for access to open this video.',
    };
    for (final MapEntry(key: code, value: sentence) in cases.entries) {
      testWidgets('ENT-12: $code says what opens it, with no Retry', (
        tester,
      ) async {
        final cubit = _Cubit();
        whenListen(
          cubit,
          const Stream<VideoPlayerState>.empty(),
          initialState: VideoPlayerError(code),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: BlocProvider<VideoPlayerCubit>.value(
              value: cubit,
              child: VideoPlayerView(topicId: 't', random: Random(1)),
            ),
          ),
        );
        expect(find.text(sentence), findsOneWidget);
        expect(find.byIcon(AppIcons.locked), findsOneWidget);
        expect(find.text('Back to topic'), findsOneWidget);
        expect(find.text('Retry'), findsNothing);
      });
    }

    testWidgets('ENT-12: a network failure keeps Retry', (tester) async {
      final cubit = _Cubit();
      whenListen(
        cubit,
        const Stream<VideoPlayerState>.empty(),
        initialState: const VideoPlayerError('network'),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: BlocProvider<VideoPlayerCubit>.value(
            value: cubit,
            child: VideoPlayerView(topicId: 't', random: Random(1)),
          ),
        ),
      );
      expect(
        find.text(
          "Couldn't load the video. Check your connection and try again.",
        ),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
    });
  });
}
