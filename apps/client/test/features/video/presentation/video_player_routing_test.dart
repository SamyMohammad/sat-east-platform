import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/video/surface_video_engine.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';
import 'package:sat_east_client/features/video/domain/entities/video_playback.dart';
import 'package:sat_east_client/features/video/domain/entities/video_settings.dart';
import 'package:sat_east_client/features/video/domain/entities/watched_span.dart';
import 'package:sat_east_client/features/video/domain/repositories/video_repository.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_lesson_cubit.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_cubit.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_state.dart';
import 'package:video_player/video_player.dart';

import '../../../core/router/fake_course_map_cubit.dart';
import '../../../core/router/fake_topic_cubit.dart';

class _Lesson extends MockCubit<TopicDetail?> implements VideoLessonCubit {}

class _Timer implements Timer {
  @override
  bool isActive = true;
  @override
  int tick = 0;
  @override
  void cancel() => isActive = false;
}

/// Single-subscription streams: leaving a video waits for their cancel, and a
/// broadcast stream's cancel future belongs to the root zone, which the
/// tester's clock never runs.
class _Engine implements VideoEngine, SurfaceVideoEngine {
  final statuses = StreamController<EngineStatus>(
    sync: true,
    onCancel: () async {},
  );
  final positions = StreamController<double>(
    sync: true,
    onCancel: () async {},
  );
  @override
  final ValueNotifier<VideoPlayerController?> surface = ValueNotifier(null);
  @override
  String get viewType => 'fake-video';
  @override
  double? get durationS => 600;
  @override
  Stream<double> get position => positions.stream;
  @override
  Stream<EngineStatus> get status => statuses.stream;
  @override
  Stream<AppError> get fatalErrors =>
      StreamController<AppError>(onCancel: () async {}).stream;
  @override
  Future<Result<void>> attach(VideoPlayback playback) async =>
      const Success(null);
  @override
  void play() {}
  @override
  void pause() {}
  @override
  void seek(double s) {}
  @override
  void setRate(double r) {}
  @override
  void setVolume(double v) {}
  @override
  Future<bool> requestFullscreen() async => true;
  @override
  Future<bool> exitFullscreen() async => false;
  @override
  Future<void> dispose() async {
    unawaited(statuses.close());
    unawaited(positions.close());
  }
}

class _Repo implements VideoRepository {
  /// Grants and saves, in the order they were asked for.
  final log = <String>[];
  Completer<Result<({int pct, bool done})>>? pendingSave;

  @override
  Future<Result<VideoPlayback>> requestPlayback(
    String assetId, {
    String? sessionId,
  }) async {
    log.add('grant $assetId');
    return Success(
      HlsPlayback(
        hlsUrl: 'https://cdn.test/v.m3u8',
        expiresAt: DateTime.utc(2030),
        watermarkName: 'Sara Ali',
        watermarkShortId: '3FA2C1',
        resumeS: 12,
        sessionId: 's-$assetId',
      ),
    );
  }

  @override
  Future<Result<VideoSettings>> loadSettings() async => const Success(
    VideoSettings(progressIntervalS: 15, watermarkMoveS: 7),
  );

  @override
  Future<Result<({int pct, bool done})>> saveProgress(
    String assetId,
    WatchedSpan span,
    int positionS, {
    String? sessionId,
  }) async {
    log.add('save $assetId');
    return pendingSave?.future ?? const Success((pct: 50, done: false));
  }
}

TopicVideo _video(String id, {required bool done}) => TopicVideo(
  assetId: id,
  title: id,
  durationS: 600,
  provider: VideoProvider.r2Hls,
  pct: done ? 90 : 0,
  lastPositionS: 0,
  done: done,
);

/// [first] is watched; after it comes [second], unless there is none.
TopicDetail _topic({bool second = true}) => TopicDetail(
  id: 't1',
  title: 'Linear equations',
  sortLabel: '1.1',
  status: TopicStatus.open,
  practiceCount: 0,
  practiceMin: 10,
  quiz: const QuizAvailable(),
  staffPreview: true,
  notes: const [],
  notesDone: true,
  videos: [
    _video('v1', done: true),
    if (second) _video('v2', done: false),
  ],
  videoDone: !second,
);

void main() {
  setUpAll(preloadDeferredRoutes);

  late _Repo repo;
  late List<_Engine> engines;
  late List<VideoPlayerCubit> players;

  Future<GoRouter> pump(
    WidgetTester tester, {
    required bool pushed,
    TopicDetail? topic,
  }) async {
    repo = _Repo();
    engines = [];
    players = [];
    await registerFakeCourseMapCubit();
    await registerFakeTopicCubit();
    getIt
      ..registerFactory<VideoPlayerCubit>(() {
        final engine = _Engine();
        engines.add(engine);
        final player = VideoPlayerCubit(
          repo,
          (_) => engine,
          periodic: (_, _) => _Timer(),
          now: () => DateTime.utc(2026, 10, 25),
        );
        players.add(player);
        return player;
      })
      ..registerFactory<VideoLessonCubit>(() {
        final lesson = _Lesson();
        whenListen(
          lesson,
          const Stream<TopicDetail?>.empty(),
          initialState: topic ?? _topic(),
        );
        when(() => lesson.load(any())).thenAnswer((_) async {});
        return lesson;
      });
    addTearDown(() async {
      await getIt.unregister<VideoPlayerCubit>();
      await getIt.unregister<VideoLessonCubit>();
      await unregisterFakeTopicCubit();
      await unregisterFakeCourseMapCubit();
    });
    final router = createRouter(
      initialLocation: pushed
          ? AppRoutes.topic('t1')
          : AppRoutes.video('t1', 'v1'),
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    );
    await _settle(tester);
    if (pushed) {
      unawaited(router.push(AppRoutes.video('t1', 'v1')));
      await _settle(tester);
    }
    return router;
  }

  /// Watches a stretch of the newest video, then lets it end.
  Future<void> finish(WidgetTester tester) async {
    for (var s = 12; s <= 26; s++) {
      engines.last.positions.add(s.toDouble());
    }
    engines.last.statuses.add(EngineStatus.ended);
    await _settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  String path(GoRouter router) =>
      router.routerDelegate.currentConfiguration.last.matchedLocation;

  for (final pushed in [false, true]) {
    final how = pushed ? 'pushed from the topic' : 'opened directly';

    testWidgets('LRN-02: "Next video" plays it in a new player ($how)', (
      tester,
    ) async {
      final router = await pump(tester, pushed: pushed);
      repo.pendingSave = Completer();
      await finish(tester);

      await tester.tap(find.text('Next video'));
      await _settle(tester);
      // The first video is still saving: nothing is replaced yet.
      expect(repo.log, ['grant v1', 'save v1']);
      final save = repo.pendingSave!;
      repo.pendingSave = null;
      save.complete(const Success((pct: 90, done: true)));
      await _settle(tester);

      expect(repo.log, ['grant v1', 'save v1', 'grant v2']);
      expect(players, hasLength(2));
      expect(players.last.state, isA<VideoPlayerReady>());
      expect(path(router), AppRoutes.video('t1', 'v2'));

      // Leaving the second video still sends its last span.
      for (var s = 12; s <= 26; s++) {
        engines.last.positions.add(s.toDouble());
      }
      await tester.tap(find.byType(BackButton));
      await _settle(tester);
      expect(repo.log.last, 'save v2');
      expect(path(router), AppRoutes.topic('t1'));
      await unmount(tester);
    });

    testWidgets('LRN-02: the end card "Back to topic" lands there ($how)', (
      tester,
    ) async {
      final router = await pump(
        tester,
        pushed: pushed,
        topic: _topic(second: false),
      );
      await finish(tester);

      await tester.tap(find.text('Back to topic'));
      await _settle(tester);

      expect(path(router), AppRoutes.topic('t1'));
      await unmount(tester);
    });

    testWidgets(
      'LRN-02: Alt+Left from the next video lands on the topic ($how)',
      (tester) async {
        final router = await pump(tester, pushed: pushed);
        await finish(tester);
        await tester.tap(find.text('Next video'));
        await _settle(tester);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await _settle(tester);

        expect(path(router), AppRoutes.topic('t1'));
        await unmount(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }
}

/// Lets the route change and its transition finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}
