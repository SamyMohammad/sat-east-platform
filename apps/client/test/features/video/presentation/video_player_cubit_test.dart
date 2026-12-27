import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/video/surface_video_engine.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/video/data/datasources/video_remote_data_source.dart';
import 'package:sat_east_client/features/video/data/repositories/video_repository_impl.dart';
import 'package:sat_east_client/features/video/domain/entities/video_playback.dart';
import 'package:sat_east_client/features/video/domain/entities/video_settings.dart';
import 'package:sat_east_client/features/video/domain/entities/watched_span.dart';
import 'package:sat_east_client/features/video/domain/repositories/video_repository.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_lesson_cubit.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_cubit.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_state.dart';
import 'package:sat_east_client/features/video/presentation/screens/video_player_screen.dart';
import 'package:video_player/video_player.dart';

import '../../../core/router/fake_course_map_cubit.dart';
import '../../../core/router/fake_skills_cubit.dart';

class _Lesson extends Cubit<TopicDetail?> implements VideoLessonCubit {
  _Lesson() : super(null);
  @override
  Future<void> load(String topicId) async {}
}

class _Timer implements Timer {
  _Timer(this.callback, this.period);
  final void Function(Timer) callback;
  final Duration period;
  @override
  bool isActive = true;
  @override
  int tick = 0;
  void fire() {
    if (isActive) {
      tick++;
      callback(this);
    }
  }

  @override
  void cancel() => isActive = false;
}

class _Engine implements VideoEngine, FullscreenVideoEngine {
  final StreamController<double> positions = StreamController<double>.broadcast(
    sync: true,
  );
  final StreamController<EngineStatus> statuses =
      StreamController<EngineStatus>.broadcast(sync: true);
  final StreamController<AppError> errors =
      StreamController<AppError>.broadcast(sync: true);
  final StreamController<bool> fullscreens = StreamController<bool>.broadcast(
    sync: true,
  );
  final attached = <VideoPlayback>[];
  final rates = <double>[];
  final volumes = <double>[];
  final seeks = <double>[];
  int plays = 0;
  int pauses = 0;
  int disposals = 0;
  bool fullscreen = false;
  bool fullscreenFails = false;

  /// What the engine reports after a request or an exit; null means it
  /// reaches the requested state.
  bool? reportedFullscreen;
  Result<void> attachResult = const Success(null);
  Completer<Result<void>>? pendingAttach;
  @override
  String get viewType => 'fake-video';
  @override
  double? get durationS => 600;
  @override
  Stream<double> get position => positions.stream;
  @override
  Stream<EngineStatus> get status => statuses.stream;
  @override
  Stream<AppError> get fatalErrors => errors.stream;
  @override
  Stream<bool> get fullscreenChanges => fullscreens.stream;
  @override
  Future<Result<void>> attach(VideoPlayback playback) async {
    attached.add(playback);
    return pendingAttach?.future ?? attachResult;
  }

  @override
  void play() => plays++;
  @override
  void pause() => pauses++;
  @override
  void seek(double s) => seeks.add(s);
  @override
  void setRate(double r) => rates.add(r);
  @override
  void setVolume(double v) => volumes.add(v);
  @override
  Future<bool> requestFullscreen() async {
    if (fullscreenFails) throw StateError('Fullscreen refused');
    return fullscreen = reportedFullscreen ?? true;
  }

  @override
  Future<bool> exitFullscreen() async =>
      fullscreen = reportedFullscreen ?? false;
  @override
  Future<void> dispose() async {
    disposals++;
  }

  Future<void> disposeStreams() async {
    await positions.close();
    await statuses.close();
    await errors.close();
    await fullscreens.close();
  }
}

/// A desktop engine: its full screen is a window that must be handed back.
class _WindowEngine extends _Engine implements WindowFullscreenVideoEngine {
  int restores = 0;
  @override
  Future<void> restoreWindow() async {
    restores++;
    fullscreen = false;
  }
}

class _WidgetWindowEngine extends _WindowEngine implements SurfaceVideoEngine {
  @override
  final ValueNotifier<VideoPlayerController?> surface = ValueNotifier(null);
}

/// Its subscriptions can be cancelled inside `testWidgets`: a broadcast
/// stream's cancel future belongs to the root zone, which the tester's clock
/// never runs.
class _PumpEngine extends _Engine {
  final moves = StreamController<double>(sync: true, onCancel: () async {});
  @override
  Stream<double> get position => moves.stream;
  @override
  Stream<EngineStatus> get status =>
      StreamController<EngineStatus>(onCancel: () async {}).stream;
  @override
  Stream<AppError> get fatalErrors =>
      StreamController<AppError>(onCancel: () async {}).stream;
  @override
  Stream<bool> get fullscreenChanges =>
      StreamController<bool>(onCancel: () async {}).stream;
  @override
  Future<void> dispose() async {
    unawaited(moves.close());
    await super.dispose();
  }
}

class _Observer extends BlocObserver {
  final errors = <Object>[];
  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    errors.add(error);
    super.onError(bloc, error, stackTrace);
  }
}

HlsPlayback _grant(String? session, {int resumeS = 12}) => HlsPlayback(
  hlsUrl: 'https://cdn.test/v.m3u8',
  expiresAt: DateTime.utc(2030),
  watermarkName: 'Sara Ali',
  watermarkShortId: '3FA2C1',
  resumeS: resumeS,
  sessionId: session,
);

const _superseded = Failure<({int pct, bool done})>(
  AppError('playback_superseded'),
);

class _Repo implements VideoRepository {
  int requests = 0;
  final requestSessions = <String?>[];
  final saves = <(String, WatchedSpan, int)>[];
  final saveSessions = <String?>[];
  int takeovers = 0;
  Result<VideoPlayback> playback = Success(_grant('s1'));

  /// Overrides [playback]: a takeover (null session) starts a new session, a
  /// renewal answers with the session it was given, like the server.
  bool serverSessions = false;
  Result<VideoPlayback> Function(String? sessionId)? onRequest;
  Result<({int pct, bool done})> Function(String? sessionId)? onSave;
  Result<VideoSettings> settings = const Success(
    VideoSettings(progressIntervalS: 15, watermarkMoveS: 7),
  );
  Result<({int pct, bool done})> progress = const Success(
    (pct: 80, done: true),
  );
  Completer<Result<VideoPlayback>>? pendingPlayback;
  Completer<Result<({int pct, bool done})>>? pendingSave;
  @override
  Future<Result<VideoPlayback>> requestPlayback(
    String assetId, {
    String? sessionId,
  }) async {
    requests++;
    requestSessions.add(sessionId);
    if (sessionId == null) takeovers++;
    final custom = onRequest;
    if (custom != null) return custom(sessionId);
    if (serverSessions) {
      return Success(_grant(sessionId ?? 's$takeovers'));
    }
    return pendingPlayback?.future ?? playback;
  }

  @override
  Future<Result<VideoSettings>> loadSettings() async => settings;
  @override
  Future<Result<({int pct, bool done})>> saveProgress(
    String assetId,
    WatchedSpan span,
    int positionS, {
    String? sessionId,
  }) async {
    saves.add((assetId, span, positionS));
    saveSessions.add(sessionId);
    return pendingSave?.future ?? onSave?.call(sessionId) ?? progress;
  }
}

Future<void> _drain() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.value();
  }
}

void main() {
  setUpAll(preloadDeferredRoutes);
  late _Repo repo;
  late _Engine engine;
  late VideoPlayerCubit cubit;
  late List<_Timer> timers;
  late DateTime now;
  late _Observer observer;
  final previousObserver = Bloc.observer;
  setUp(() {
    observer = _Observer();
    Bloc.observer = observer;
    repo = _Repo();
    engine = _Engine();
    timers = [];
    now = DateTime.utc(2026, 10, 25);
    Timer periodic(Duration period, void Function(Timer) callback) {
      final timer = _Timer(callback, period);
      timers.add(timer);
      return timer;
    }

    cubit = VideoPlayerCubit(
      repo,
      (_) => engine,
      periodic: periodic,
      now: () => now,
    );
  });
  tearDown(() async {
    await cubit.close();
    await engine.disposeStreams();
    Bloc.observer = previousObserver;
  });
  Future<void> load() => cubit.load('v', VideoProvider.r2Hls);

  for (final refusesExit in [false, true]) {
    testWidgets(
      'LRN-02: Ctrl+3 clears the fullscreen portal (refusal: $refusesExit)',
      (tester) async {
        await registerFakeCourseMapCubit();
        registerFakeSkillsCubit();
        addTearDown(unregisterFakeCourseMapCubit);
        addTearDown(unregisterFakeSkillsCubit);
        final window = _WidgetWindowEngine();
        final player = VideoPlayerCubit(
          repo,
          (_) => window,
          periodic: (period, callback) => _Timer(callback, period),
          now: () => now,
        );
        getIt
          ..registerFactory<VideoPlayerCubit>(() => player)
          ..registerFactory<VideoLessonCubit>(_Lesson.new);
        addTearDown(() async {
          await getIt.unregister<VideoPlayerCubit>();
          await getIt.unregister<VideoLessonCubit>();
          // Their futures belong to the test's fake clock, which has stopped.
          unawaited(player.close());
          unawaited(window.disposeStreams());
          window.surface.dispose();
        });
        final router = createRouter(
          initialLocation: AppRoutes.video('t1', 'v'),
        );
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          router.dispose();
        });
        await tester.pumpWidget(
          MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await player.toggleFullscreen();
        await tester.pump();
        final portal = tester
            .widget<OverlayPortal>(
              find
                  .descendant(
                    of: find.byType(VideoPlayerScreen),
                    matching: find.byType(OverlayPortal),
                  )
                  .first,
            )
            .controller;
        expect(portal.isShowing, isTrue);
        if (refusesExit) window.reportedFullscreen = true;
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        // Leaving waits for the player to close. Cancelling its subscriptions
        // completes outside the fake clock, so the real loop has to turn.
        for (var i = 0; i < 5; i++) {
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
          await tester.pump();
        }
        await tester.pump(const Duration(milliseconds: 400));
        expect(router.state.matchedLocation, AppRoutes.skills);
        expect((player.state as VideoPlayerReady).fullscreen, isFalse);
        expect(portal.isShowing, isFalse);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }

  void advance() {
    for (var s = 12; s <= 26; s++) {
      engine.positions.add(s.toDouble());
    }
  }

  void tick() {
    for (final timer in timers.toList()) {
      timer.fire();
    }
  }

  test('LRN-02: load passes resume to attach and settings to Ready', () async {
    final states = <VideoPlayerState>[];
    final subscription = cubit.stream.listen(states.add);
    await load();
    expect(engine.attached.single.resumeS, 12);
    final ready = cubit.state as VideoPlayerReady;
    expect(ready.positionS, 12);
    expect(ready.watermarkMoveS, 7);
    // Stream listeners receive the last emit on a later microtask.
    await Future<void>.delayed(Duration.zero);
    expect(states.whereType<VideoPlayerLoading>(), isNotEmpty);
    expect(states.last, isA<VideoPlayerReady>());
    await subscription.cancel();
  });
  test('LRN-02: repository error is visible and retry loads again', () async {
    repo.playback = const Failure(AppError('video_needed'));
    await load();
    expect((cubit.state as VideoPlayerError).code, 'video_needed');
    repo.playback = Success(_grant('s1', resumeS: 0));
    await cubit.retry();
    expect(cubit.state, isA<VideoPlayerReady>());
  });
  test('LRN-02: settings failure stops before attaching', () async {
    repo.settings = const Failure(AppError('internal'));
    await load();
    expect((cubit.state as VideoPlayerError).code, 'internal');
    expect(engine.attached, isEmpty);
  });
  test('LRN-02: unsupported attach returns an error', () async {
    engine.attachResult = const Failure(AppError('unsupported'));
    await load();
    expect((cubit.state as VideoPlayerError).code, 'unsupported');
  });
  test('LRN-02: heartbeat sends pending spans and uses server done', () async {
    await load();
    advance();
    tick();
    await _drain();
    expect(repo.saves.single.$1, 'v');
    expect(repo.saves.single.$2.fromS, 12);
    expect(repo.saves.single.$2.toS, 26);
    expect(repo.saves.single.$3, 26);
    expect((cubit.state as VideoPlayerReady).done, isTrue);
    tick();
    await _drain();
    expect(repo.saves, hasLength(1));
  });
  test('LRN-02: playing toggle pauses and flushes', () async {
    await load();
    engine.statuses.add(EngineStatus.playing);
    advance();
    await cubit.togglePlay();
    expect(engine.pauses, 1);
    expect(repo.saves, hasLength(1));
    engine.statuses.add(EngineStatus.paused);
    await cubit.togglePlay();
    expect(engine.plays, 1);
  });
  test('SEC-13: hiding content pauses a playing video and flushes', () async {
    await load();
    engine.statuses.add(EngineStatus.playing);
    advance();

    cubit.setContentHidden(hidden: true);
    await _drain();

    expect(engine.pauses, 1);
    expect(repo.saves, hasLength(1));
  });
  test('SEC-13: a play whose status is still on its way is paused', () async {
    await load();

    cubit.setContentHidden(hidden: true);
    engine.statuses.add(EngineStatus.playing);

    expect(engine.pauses, 2);
  });
  test('SEC-13: hiding before the video is ready pauses nothing', () async {
    cubit.setContentHidden(hidden: true);

    expect(engine.pauses, 0);
  });
  test('SEC-13: play does not start while content is hidden', () async {
    await load();
    cubit.setContentHidden(hidden: true);

    await cubit.togglePlay();

    expect(engine.plays, 0);
  });
  test('SEC-13: play works again once content is shown', () async {
    await load();
    cubit
      ..setContentHidden(hidden: true)
      ..setContentHidden(hidden: false);

    await cubit.togglePlay();

    expect(engine.plays, 1);
  });
  test('SEC-13: a recovery does not resume playback while hidden', () async {
    await load();
    engine.statuses.add(EngineStatus.playing);
    cubit.setContentHidden(hidden: true);
    // The watchdog fires while the video was playing, as recovery starts.
    engine.errors.add(const AppError('internal'));
    await _drain();

    expect(engine.plays, 0);
  });
  test(
    'LRN-02: seek flushes old coverage and excludes skipped seconds',
    () async {
      await load();
      advance();
      cubit.seek(90);
      await _drain();
      engine.positions.add(90);
      engine.positions.add(91);
      tick();
      await _drain();
      expect(engine.seeks, [90]);
      expect(repo.saves.map((s) => (s.$2.fromS, s.$2.toS)), [
        (12, 26),
        (90, 91),
      ]);
    },
  );
  test(
    'SEC-01: fatal error recovers at current position, fourth fails',
    () async {
      await load();
      advance();
      for (var i = 0; i < 3; i++) {
        engine.errors.add(const AppError('internal'));
        await _drain();
      }
      expect(repo.requests, 4);
      expect(engine.attached.last.resumeS, 26);
      engine.errors.add(const AppError('internal'));
      await _drain();
      expect((cubit.state as VideoPlayerError).code, 'internal');
      expect(repo.requests, 4);
    },
  );
  test('LRN-02: recovery preserves speed and fullscreen changes', () async {
    await load();
    repo.pendingPlayback = Completer();
    engine.errors.add(const AppError('internal'));
    await _drain();
    cubit.setRate(1.5);
    await cubit.toggleFullscreen();
    repo.pendingPlayback!.complete(repo.playback);
    await _drain();
    final ready = cubit.state as VideoPlayerReady;
    expect(ready.rate, 1.5);
    expect(ready.fullscreen, isTrue);
    expect(engine.rates.last, 1.5);
  });
  test('SEC-01: stall at ten seconds requests a fresh grant', () async {
    await load();
    engine.statuses.add(EngineStatus.playing);
    now = now.add(const Duration(seconds: 10));
    tick();
    await _drain();
    expect(repo.requests, 2);
  });
  test('SEC-01: buffering stall also requests a fresh grant', () async {
    await load();
    engine.statuses.add(EngineStatus.playing);
    engine.statuses.add(EngineStatus.buffering);
    now = now.add(const Duration(seconds: 10));
    tick();
    await _drain();
    expect(repo.requests, 2);
  });
  test('SEC-01: recovery allowance renews after a minute', () async {
    await load();
    for (var i = 0; i < 3; i++) {
      engine.errors.add(const AppError('internal'));
      await _drain();
    }
    now = now.add(const Duration(seconds: 61));
    engine.errors.add(const AppError('internal'));
    await _drain();
    expect(cubit.state, isA<VideoPlayerReady>());
  });
  group('LRN-02: a failed progress save', () {
    const offline = Failure<({int pct, bool done})>(AppError('network'));

    /// Fires the live timers of one period: 15 s heartbeat, 45 s grace,
    /// anything else is the backoff.
    void fire(int seconds) {
      for (final timer in timers.toList()) {
        if (timer.period == Duration(seconds: seconds)) timer.fire();
      }
    }

    List<(int, int)> sent() => [
      for (final save in repo.saves) (save.$2.fromS, save.$2.toS),
    ];

    VideoPlayerReady ready() => cubit.state as VideoPlayerReady;

    void watch(int from, int to) {
      for (var s = from; s <= to; s++) {
        engine.positions.add(s.toDouble());
      }
    }

    Future<void> failFirstHeartbeat() async {
      repo.onSave = (_) => offline;
      await load();
      engine.statuses.add(EngineStatus.playing);
      advance();
      fire(15);
      await _drain();
    }

    test('keeps playing, retries and clears the notice', () async {
      await failFirstHeartbeat();
      expect(ready().saveFailed, isTrue);
      expect(engine.pauses, 0);

      repo.onSave = null;
      fire(2);
      await _drain();

      expect(ready().saveFailed, isFalse);
      expect(sent(), [(12, 26), (12, 26)]);
    });

    test('keeps every span, one save at a time, none counted twice', () async {
      await failFirstHeartbeat();
      watch(27, 40);
      fire(15);
      await _drain();
      // The heartbeat during the backoff only queues.
      expect(repo.saves, hasLength(1));

      fire(2);
      await _drain();
      expect(sent(), [(12, 26), (12, 26)]);

      repo.onSave = null;
      fire(4);
      await _drain();

      expect(sent(), [(12, 26), (12, 26), (12, 26), (26, 40)]);
    });

    test('backs off 2, 4, 8 and then one heartbeat', () async {
      await failFirstHeartbeat();
      for (final seconds in [2, 4, 8, 15]) {
        final retry = timers.lastWhere(
          (t) => t.isActive && t.period.inSeconds != 45,
        );
        expect(retry.period.inSeconds, seconds);
        if (seconds != 15) {
          retry.fire();
          await _drain();
        }
      }
      expect(
        timers.where((t) => t.isActive && t.period.inSeconds == 45),
        hasLength(1),
      );
    });

    test('stops with the error when three heartbeats pass', () async {
      await failFirstHeartbeat();

      fire(45);
      await _drain();

      expect((cubit.state as VideoPlayerError).code, 'network');
      expect(engine.pauses, greaterThan(0));
      expect(timers.every((timer) => !timer.isActive), isTrue);
    });

    test('a success ends the grace period', () async {
      await failFirstHeartbeat();
      repo.onSave = null;
      fire(2);
      await _drain();

      fire(45);

      expect(cubit.state, isA<VideoPlayerReady>());
    });

    for (final code in [
      'playback_superseded',
      'access_expired',
      'not_enrolled',
      'device_revoked',
      'not_authenticated',
      'forbidden',
    ]) {
      test('stops at once on $code, also after a network failure', () async {
        await failFirstHeartbeat();
        repo.onSave = (_) => Failure(AppError(code));

        fire(2);
        await _drain();

        expect((cubit.state as VideoPlayerError).code, code);
        expect(timers.every((timer) => !timer.isActive), isTrue);
        await cubit.close();
        expect(repo.saves, hasLength(2));
      });
    }

    test('close during a pending retry sends what is left once', () async {
      await failFirstHeartbeat();
      watch(27, 40);
      repo.onSave = null;

      await cubit.close();

      expect(sent(), [(12, 26), (12, 26), (26, 40)]);
      expect(repo.saveSessions, ['s1', 's1', 's1']);
      expect(timers.every((timer) => !timer.isActive), isTrue);
    });

    test('close while still offline tries once and finishes', () async {
      await failFirstHeartbeat();
      watch(27, 40);

      await cubit.close();

      expect(sent(), [(12, 26), (12, 26)]);
    });

    test('pause and seek during a retry queue without sending', () async {
      await failFirstHeartbeat();
      watch(27, 30);
      cubit.seek(90);
      watch(90, 95);
      await cubit.togglePlay();
      engine.statuses.add(EngineStatus.paused);
      await _drain();
      expect(repo.saves, hasLength(1));

      repo.onSave = null;
      fire(2);
      await _drain();

      expect(sent(), [(12, 26), (12, 26), (26, 30), (90, 95)]);
    });

    test('Retry restores position, speed, playing and the spans', () async {
      await failFirstHeartbeat();
      cubit.setRate(1.5);
      watch(27, 40);
      fire(45);
      await _drain();
      repo.onSave = null;
      final plays = engine.plays;

      await cubit.retry();
      await _drain();

      expect(repo.requestSessions, [null, 's1']);
      expect(engine.attached.last.resumeS, 40);
      expect(ready().rate, 1.5);
      expect(ready().saveFailed, isFalse);
      expect(engine.rates.last, 1.5);
      expect(engine.plays, plays + 1);
      expect(sent(), [(12, 26), (12, 26), (26, 40)]);
    });

    test('a Retry that fails keeps the place for the next one', () async {
      await failFirstHeartbeat();
      fire(45);
      await _drain();
      repo.playback = const Failure(AppError('network'));
      await cubit.retry();
      repo
        ..playback = Success(_grant('s1'))
        ..onSave = null;

      await cubit.retry();
      await _drain();

      expect(engine.attached.last.resumeS, 26);
      expect(repo.requestSessions, [null, 's1', 's1']);
      expect(sent().last, (12, 26));
    });

    test('spans still waiting move to the renewed session', () async {
      await failFirstHeartbeat();
      fire(45);
      await _drain();
      repo
        ..playback = Success(_grant('s9'))
        ..onSave = (session) =>
            session == 's9' ? const Success((pct: 80, done: false)) : offline;

      await cubit.retry();
      await _drain();

      expect(repo.saveSessions.last, 's9');
    });
  });
  test(
    'LRN-02: close flushes once, disposes and stops later timer work',
    () async {
      await load();
      advance();
      await cubit.close();
      tick();
      await cubit.close();
      expect(repo.saves, hasLength(1));
      expect(engine.disposals, 1);
      expect(timers.every((timer) => !timer.isActive), isTrue);
    },
  );
  test(
    'LRN-02: in-flight progress response during close emits nothing',
    () async {
      await load();
      advance();
      repo.pendingSave = Completer();
      tick();
      await _drain();
      final states = <VideoPlayerState>[];
      final subscription = cubit.stream.listen(states.add);
      final closing = cubit.close();
      repo.pendingSave!.complete(const Success((pct: 80, done: true)));
      await closing;
      await _drain();
      expect(states, isEmpty);
      expect(repo.saves, hasLength(1));
      await subscription.cancel();
    },
  );
  test('LRN-02: error then close still flushes pending coverage', () async {
    await load();
    advance();
    engine.fullscreenFails = true;
    await cubit.toggleFullscreen();
    expect(cubit.state, isA<VideoPlayerError>());
    await cubit.close();
    expect(repo.saves, hasLength(1));
    expect((repo.saves.single.$2.fromS, repo.saves.single.$2.toS), (12, 26));
  });
  test(
    'LRN-02: error then retry flushes before replacing the tracker',
    () async {
      await load();
      advance();
      engine.fullscreenFails = true;
      await cubit.toggleFullscreen();
      await cubit.retry();
      expect(repo.saves, hasLength(1));
      expect(cubit.state, isA<VideoPlayerReady>());
    },
  );
  test('LRN-02: load response after close cannot attach or emit', () async {
    repo.pendingPlayback = Completer();
    final loading = load();
    await _drain();
    await cubit.close();
    repo.pendingPlayback!.complete(repo.playback);
    await loading;
    expect(engine.attached, isEmpty);
  });
  test('LRN-02: attach response after close cannot emit Ready', () async {
    engine.pendingAttach = Completer();
    final loading = load();
    await _drain();
    expect(engine.attached, hasLength(1));
    await cubit.close();
    engine.pendingAttach!.complete(const Success(null));
    await loading;
    expect(cubit.state, isNot(isA<VideoPlayerReady>()));
    expect(engine.disposals, 1);
  });
  test(
    'LRN-02: heartbeat saves are serialized while a response is pending',
    () async {
      await load();
      advance();
      repo.pendingSave = Completer();
      tick();
      await _drain();
      for (var s = 27; s <= 40; s++) {
        engine.positions.add(s.toDouble());
      }
      tick();
      await _drain();
      expect(repo.saves, hasLength(1));
      repo.pendingSave!.complete(const Success((pct: 80, done: true)));
      await _drain();
      expect(repo.saves.map((s) => (s.$2.fromS, s.$2.toS)), [
        (12, 26),
        (26, 40),
      ]);
    },
  );
  test('LRN-02: rate accepts the six speeds and ignores others', () async {
    await load();
    [0.75, 1.25, 1.5, 1.75, 2.0, 1.0, 3.0, 0.5].forEach(cubit.setRate);
    expect(engine.rates, [0.75, 1.25, 1.5, 1.75, 2, 1]);
    expect((cubit.state as VideoPlayerReady).rate, 1);
  });
  test('LRN-02: speed and volume carry to the next video', () async {
    await load();
    cubit
      ..setRate(1.75)
      ..setVolume(0.4);
    engine.rates.clear();
    engine.volumes.clear();

    await cubit.load('w');

    final ready = cubit.state as VideoPlayerReady;
    expect((ready.rate, ready.volume), (1.75, 0.4));
    expect(engine.rates, [1.75]);
    expect(engine.volumes, [0.4]);
  });
  test('LRN-02: mute silences and unmute restores the volume', () async {
    await load();
    cubit
      ..setVolume(0.4)
      ..toggleMute();
    expect((cubit.state as VideoPlayerReady).muted, isTrue);
    cubit.toggleMute();
    expect(engine.volumes, [0.4, 0, 0.4]);
    expect((cubit.state as VideoPlayerReady).muted, isFalse);
  });
  test('LRN-02: unmuting at zero volume brings the sound back', () async {
    await load();
    cubit
      ..setVolume(0)
      ..toggleMute();
    expect((cubit.state as VideoPlayerReady).volume, 1);
    expect(engine.volumes.last, 1);
  });
  test('LRN-02: replay starts again from zero and plays', () async {
    await load();
    cubit.replay();
    expect(engine.seeks, [0]);
    expect(engine.plays, 1);
  });
  test('SEC-13: replay does not play while content is hidden', () async {
    await load();
    cubit
      ..setContentHidden(hidden: true)
      ..replay();
    expect(engine.plays, 0);
  });
  // The web engine reports every 250 ms, video_player (native) every 100 ms.
  for (final tickMs in [100, 250]) {
    test('LRN-02: 2x at a $tickMs ms tick is counted in full', () async {
      await load();
      cubit.setRate(2);
      final step = tickMs * 2 / 1000;
      for (var i = 1; i <= 30 / step; i++) {
        engine.positions.add(12 + i * step);
      }
      tick();
      await _drain();
      expect(repo.saves.map((s) => (s.$2.fromS, s.$2.toS)), [(12, 42)]);
    });
  }
  test('LRN-02: fullscreen toggles and browser Escape updates state', () async {
    await load();
    await cubit.toggleFullscreen();
    expect(engine.fullscreen, isTrue);
    expect((cubit.state as VideoPlayerReady).fullscreen, isTrue);
    engine.fullscreens.add(false);
    expect((cubit.state as VideoPlayerReady).fullscreen, isFalse);
    await cubit.toggleFullscreen();
    await cubit.toggleFullscreen();
    expect(engine.fullscreen, isFalse);
  });

  group('SEC-13: full screen on a desktop window', () {
    late _WindowEngine window;
    late VideoPlayerCubit desktop;
    setUp(() {
      window = _WindowEngine();
      desktop = VideoPlayerCubit(
        repo,
        (_) => window,
        periodic: (period, callback) {
          final timer = _Timer(callback, period);
          timers.add(timer);
          return timer;
        },
        now: () => now,
      );
    });
    tearDown(() async {
      await desktop.close();
      await window.disposeStreams();
    });

    test(
      'a refused request does not claim full screen or fail playback',
      () async {
        await desktop.load('v', VideoProvider.r2Hls);
        window.reportedFullscreen = false;
        await desktop.toggleFullscreen();
        final ready = desktop.state as VideoPlayerReady;
        expect(ready.fullscreen, isFalse);
        expect(window.fullscreen, isFalse);
      },
    );

    test(
      'a refused exit stays in full screen, so the button still works',
      () async {
        await desktop.load('v', VideoProvider.r2Hls);
        await desktop.toggleFullscreen();
        window.reportedFullscreen = true;
        await desktop.toggleFullscreen();
        expect((desktop.state as VideoPlayerReady).fullscreen, isTrue);
        window.reportedFullscreen = null;
        await desktop.toggleFullscreen();
        expect((desktop.state as VideoPlayerReady).fullscreen, isFalse);
      },
    );

    test('an error from full screen hands the window back', () async {
      await desktop.load('v', VideoProvider.r2Hls);
      await desktop.toggleFullscreen();
      // The saved span comes back refused: the stream was taken over.
      repo.onSave = (_) => _superseded;
      for (var s = 12; s <= 26; s++) {
        window.positions.add(s.toDouble());
      }
      tick();
      await _drain();
      expect((desktop.state as VideoPlayerError).code, 'playback_superseded');
      expect(window.restores, 1);
      expect(window.fullscreen, isFalse);
    });

    test('an error outside full screen leaves the window alone', () async {
      await desktop.load('v', VideoProvider.r2Hls);
      repo.settings = const Failure(AppError('internal'));
      await desktop.retry();
      expect(desktop.state, isA<VideoPlayerError>());
      expect(window.restores, 0);
    });

    test('closing from full screen asks the engine to leave it', () async {
      await desktop.load('v', VideoProvider.r2Hls);
      await desktop.toggleFullscreen();
      await desktop.close();
      expect(window.fullscreen, isFalse);
      expect(window.disposals, 1);
    });
  });

  test(
    'LRN-02: a phone engine is not asked to restore anything on error',
    () async {
      await load();
      await cubit.toggleFullscreen();
      repo.onSave = (_) => _superseded;
      advance();
      tick();
      await _drain();
      expect(cubit.state, isA<VideoPlayerError>());
      expect(engine, isNot(isA<WindowFullscreenVideoEngine>()));
      expect(engine.fullscreen, isTrue);
    },
  );

  group('SEC-11: one video at a time', () {
    test('load takes the stream over and saves carry its session', () async {
      await load();
      expect(repo.requestSessions, [null]);
      advance();
      tick();
      await _drain();
      expect(repo.saveSessions, ['s1']);
    });
    test('recovery renews the held session, twice in a row', () async {
      repo.serverSessions = true;
      await load();
      for (var i = 0; i < 2; i++) {
        engine.errors.add(const AppError('internal'));
        await _drain();
      }
      expect(repo.requestSessions, [null, 's1', 's1']);
      expect(repo.takeovers, 1);
      expect((cubit.state as VideoPlayerReady).playback.sessionId, 's1');
      advance();
      tick();
      await _drain();
      expect(repo.saveSessions, ['s1']);
    });
    test('a stall renews the session and never takes over', () async {
      repo.serverSessions = true;
      await load();
      engine.statuses.add(EngineStatus.playing);
      now = now.add(const Duration(seconds: 10));
      tick();
      await _drain();
      expect(repo.requestSessions, [null, 's1']);
    });
    test('recovery refused as superseded stops without a takeover', () async {
      repo.serverSessions = true;
      await load();
      repo.onRequest = (_) => const Failure(AppError('playback_superseded'));
      engine.errors.add(const AppError('internal'));
      await _drain();
      expect((cubit.state as VideoPlayerError).code, 'playback_superseded');
      expect(repo.takeovers, 1);
      expect(engine.pauses, greaterThan(0));
      expect(observer.errors, isEmpty);
    });
    test('a heartbeat refused as superseded stops playback at once', () async {
      await load();
      repo.onSave = (_) => _superseded;
      engine.statuses.add(EngineStatus.playing);
      advance();
      tick();
      await _drain();
      expect((cubit.state as VideoPlayerError).code, 'playback_superseded');
      expect(engine.pauses, greaterThan(0));
      expect(timers.every((timer) => !timer.isActive), isTrue);
      expect(observer.errors, isEmpty);
      // Nothing more is sent for the refused session, even after a seek.
      final saves = repo.saves.length;
      tick();
      await _drain();
      await cubit.close();
      expect(repo.saves, hasLength(saves));
      expect(observer.errors, isEmpty);
    });
    test('a superseded save during close is not reported', () async {
      await load();
      advance();
      repo.onSave = (_) => _superseded;
      await cubit.close();
      expect(repo.saves, hasLength(1));
      expect(observer.errors, isEmpty);
    });
    test('Play here takes the stream over with a new session', () async {
      repo.serverSessions = true;
      await load();
      repo.onSave = (_) => _superseded;
      engine.statuses.add(EngineStatus.playing);
      advance();
      tick();
      await _drain();
      expect(cubit.state, isA<VideoPlayerError>());
      repo.onSave = null;
      await cubit.retry();
      expect(repo.requestSessions, [null, null]);
      final ready = cubit.state as VideoPlayerReady;
      expect(ready.playback.sessionId, 's2');
      engine.positions.add(12);
      for (var s = 13; s <= 20; s++) {
        engine.positions.add(s.toDouble());
      }
      tick();
      await _drain();
      expect(repo.saveSessions.last, 's2');
    });
    test('the old session flush never surfaces into the new load', () async {
      repo.serverSessions = true;
      await load();
      advance();
      repo.pendingSave = Completer();
      tick();
      await _drain();
      final states = <VideoPlayerState>[];
      final subscription = cubit.stream.listen(states.add);
      final loading = cubit.load('w');
      await _drain();
      repo.pendingSave!.complete(_superseded);
      await loading;
      await Future<void>.delayed(Duration.zero);
      await subscription.cancel();
      expect(states.whereType<VideoPlayerError>(), isEmpty);
      expect(cubit.state, isA<VideoPlayerReady>());
      expect(observer.errors, isEmpty);
      expect(repo.requestSessions, [null, null]);
    });
    test(
      'a failed flush of the old session does not fail the new load',
      () async {
        repo.serverSessions = true;
        await load();
        advance();
        repo.onSave = (_) => const Failure(AppError('network'));
        final states = <VideoPlayerState>[];
        final subscription = cubit.stream.listen(states.add);
        await cubit.load('w');
        await Future<void>.delayed(Duration.zero);
        await subscription.cancel();
        expect(states.whereType<VideoPlayerError>(), isEmpty);
        expect(cubit.state, isA<VideoPlayerReady>());
      },
    );
    test(
      'playing with watched ground replayed still sends each heartbeat',
      () async {
        await load();
        engine.statuses.add(EngineStatus.playing);
        advance();
        tick();
        await _drain();
        // The server already holds 12..26. Seek back and replay it.
        cubit.seek(12);
        await _drain();
        for (var s = 12; s <= 26; s++) {
          engine.positions.add(s.toDouble());
        }
        tick();
        await _drain();
        expect(repo.saves.map((s) => (s.$2.fromS, s.$2.toS)), [
          (12, 26),
          (12, 26),
        ]);
      },
    );
    test(
      'a throttled player with no counted span still sends a keep-alive',
      () async {
        await load();
        engine.statuses.add(EngineStatus.playing);
        // Events two seconds apart (a throttled tab) are never contiguous.
        [14.0, 16.0, 18.0, 20.0].forEach(engine.positions.add);
        tick();
        await _drain();
        expect(repo.saves, hasLength(1));
        expect(
          (repo.saves.single.$2.fromS, repo.saves.single.$2.toS),
          (20, 20),
        );
        expect(repo.saveSessions, ['s1']);
      },
    );
    test('a paused player sends no keep-alive', () async {
      await load();
      tick();
      await _drain();
      expect(repo.saves, isEmpty);
    });
  });

  group('SEC-11: only "Play here" takes the stream over', () {
    Future<void> watchAndSave() async {
      engine.statuses.add(EngineStatus.playing);
      advance();
      tick();
      await _drain();
    }

    test('Retry after a failed attach renews the granted session', () async {
      repo.serverSessions = true;
      engine.attachResult = const Failure(AppError('internal'));
      await load();
      expect(cubit.state, isA<VideoPlayerError>());
      engine.attachResult = const Success(null);

      await cubit.retry();

      expect(repo.requestSessions, [null, 's1']);
      expect(repo.takeovers, 1);
    });

    test('another video is granted without the old session', () async {
      repo.serverSessions = true;
      await load();

      await cubit.load('w');

      expect(repo.requestSessions, [null, null]);
    });

    test('a refused renewal drops its spans; "Play here" takes over', () async {
      await load();
      repo.onSave = (_) => const Failure(AppError('network'));
      await watchAndSave();
      engine.fullscreenFails = true;
      await cubit.toggleFullscreen();
      repo.onRequest = (_) => const Failure(AppError('playback_superseded'));
      await cubit.retry();
      expect((cubit.state as VideoPlayerError).code, 'playback_superseded');
      final saves = repo.saves.length;
      repo
        ..onRequest = null
        ..playback = Success(_grant('s2'))
        ..onSave = null;

      await cubit.retry();
      await _drain();

      expect(repo.requestSessions, [null, 's1', null]);
      // Spans watched under the refused session are never sent again.
      expect(repo.saves, hasLength(saves));
    });

    for (final stage in ['grant', 'attach']) {
      test('a heartbeat stopping the player during a recovery $stage keeps '
          'its error', () async {
        await load();
        engine.statuses.add(EngineStatus.playing);
        final grant = Completer<Result<VideoPlayback>>();
        final attach = Completer<Result<void>>();
        if (stage == 'grant') {
          repo.pendingPlayback = grant;
        } else {
          engine.pendingAttach = attach;
        }
        engine.errors.add(const AppError('internal'));
        await _drain();
        repo.onSave = (_) => _superseded;
        advance();
        tick();
        // The recovery left the position stream muted: the keep-alive sends.
        await _drain();
        expect((cubit.state as VideoPlayerError).code, 'playback_superseded');

        if (stage == 'grant') {
          grant.complete(const Failure(AppError('network')));
        } else {
          attach.complete(const Failure(AppError('internal')));
        }
        await _drain();

        expect((cubit.state as VideoPlayerError).code, 'playback_superseded');
      });
    }

    test('Retry while content is hidden does not play', () async {
      await load();
      engine.statuses.add(EngineStatus.playing);
      engine.fullscreenFails = true;
      await cubit.toggleFullscreen();
      cubit.setContentHidden(hidden: true);
      final plays = engine.plays;

      await cubit.retry();

      expect(cubit.state, isA<VideoPlayerReady>());
      expect(engine.plays, plays);
    });
  });

  test('LRN-02: seeking back from the end leaves the ended state', () async {
    await load();
    engine.statuses.add(EngineStatus.ended);

    cubit.seek(100);

    final ready = cubit.state as VideoPlayerReady;
    expect(ready.status, EngineStatus.paused);
    await cubit.togglePlay();
    expect(engine.plays, 1);
    expect(engine.seeks, [100]);
  });

  test('LRN-02: a seek to the very end stays ended', () async {
    await load();
    engine.statuses.add(EngineStatus.ended);

    cubit.seek(600);

    expect((cubit.state as VideoPlayerReady).status, EngineStatus.ended);
  });

  testWidgets('LRN-02: a save that never answers does not hold the player', (
    tester,
  ) async {
    final hung = Completer<Object?>();
    final pumped = _PumpEngine();
    addTearDown(pumped.disposeStreams);
    final player = VideoPlayerCubit(
      VideoRepositoryImpl(
        VideoRemoteDataSource(
          edge: (_, _) async => {
            'provider': 'r2_hls',
            'resume_s': 12,
            'session_id': '00000000-0000-4000-8000-000000000001',
            'hls_url': 'https://cdn.test/v.m3u8',
            'expires_at': 1900000000,
            'watermark': {'name': 'Sara Ali', 'short_id': '3FA2C1'},
          },
          rpc: (_, _) => hung.future,
          readSettings: () async => [
            {'key': 'video_progress_interval_s', 'value': 15},
            {'key': 'video_watermark_move_s', 'value': 7},
          ],
        ),
      ),
      (_) => pumped,
      periodic: (period, callback) => _Timer(callback, period),
      now: () => now,
    );
    await player.load('v', VideoProvider.r2Hls);
    for (var s = 12; s <= 26; s++) {
      pumped.moves.add(s.toDouble());
    }
    var closed = false;
    unawaited(player.close().then((_) => closed = true));
    await tester.pump(const Duration(seconds: 9));
    expect(closed, isFalse);

    await tester.pump(const Duration(seconds: 1));

    expect(closed, isTrue);
  });
}
