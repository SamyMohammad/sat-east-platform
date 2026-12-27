import 'dart:async';
import 'dart:ui' as ui;

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/video/surface_video_engine.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/home/domain/entities/home_summary.dart';
import 'package:sat_east_client/features/home/domain/usecases/get_home_summary.dart';
import 'package:sat_east_client/features/home/presentation/cubit/home_cubit.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';
import 'package:sat_east_client/features/video/domain/entities/video_playback.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_lesson_cubit.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_cubit.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_state.dart';
import 'package:video_player/video_player.dart';

import '../../features/auth/presentation/screens/auth_screen_harness.dart'
    as auth_screens;
import 'fake_course_map_cubit.dart';

// SEC-13, Windows screen readers: the framework semantics tree can be fine
// while one update orphans a Slider's value-indicator node, which ui::AXTree
// rejects and never recovers from. Each player Slider needs its own semantics
// container.

/// Mirrors what `flutter::AccessibilityBridge::CommitUpdates` does with each
/// update, including the `ui::AXTree` rules it can fail on.
class _AxMirror {
  final Map<int, List<int>> children = {};
  final Map<int, String> labels = {};
  final List<String> errors = [];
  Map<int, (List<int>, String)> pending = {};

  int? _parentOf(int id) {
    for (final entry in children.entries) {
      if (entry.value.contains(id)) return entry.key;
    }
    return null;
  }

  void _delete(int id) {
    (children[id] ?? const <int>[]).forEach(_delete);
    children.remove(id);
    labels.remove(id);
  }

  void commit(String step) {
    // Step 1: take reparented nodes away from their old parents.
    final removed = <int, Set<int>>{};
    for (final entry in pending.entries) {
      for (final child in entry.value.$1) {
        if (!children.containsKey(child)) continue;
        final parent = _parentOf(child);
        if (parent == null || parent == entry.key) continue;
        if (!pending.containsKey(child)) {
          errors.add('$step: $child moves $parent->${entry.key}, not resent');
        }
        (removed[parent] ??= {}).add(child);
      }
    }
    for (final entry in removed.entries) {
      for (final child in entry.value) {
        children[entry.key]!.remove(child);
        _delete(child);
      }
    }
    // Step 2: parents before children, as AXTree unserializes them.
    final rest = Map.of(pending);
    final results = <List<int>>[];
    void subtree(int id, List<int> kids, List<int> out) {
      out.add(id);
      for (final kid in kids) {
        final node = rest.remove(kid);
        if (node != null) subtree(kid, node.$1, out);
      }
    }

    while (rest.isNotEmpty) {
      final id = rest.keys.first;
      final out = <int>[];
      subtree(id, rest.remove(id)!.$1, out);
      results.add(out);
    }
    final awaited = <int>{};
    for (final id in results.reversed.expand((list) => list)) {
      if (!children.containsKey(id)) {
        if (id != 0) {
          errors.add('$step: $id will not be in the tree and is not the root');
          continue;
        }
        children[id] = [];
      }
      awaited.remove(id);
      final next = pending[id]!.$1;
      labels[id] = pending[id]!.$2;
      for (final old in [...children[id]!]) {
        if (!next.contains(old)) _delete(old);
      }
      if (next.toSet().length != next.length) {
        errors.add('$step: node $id has duplicate children $next');
      }
      for (final child in next) {
        if (children.containsKey(child)) {
          final parent = _parentOf(child);
          if (parent != null && parent != id) {
            errors.add('$step: $child reparented from $parent to $id');
          }
        } else {
          children[child] = [];
          awaited.add(child);
        }
      }
      children[id] = [...next];
    }
    if (awaited.isNotEmpty) {
      errors.add('$step: nodes left pending: $awaited');
    }
    pending = {};
  }
}

_AxMirror _mirror = _AxMirror();
String _step = '';

class _Builder implements ui.SemanticsUpdateBuilder {
  final _real = ui.SemanticsUpdateBuilder();

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final args = invocation.namedArguments;
    if (invocation.memberName == #updateNode) {
      _mirror.pending[args[#id] as int] = (
        List<int>.of(args[#childrenInTraversalOrder] as Int32List),
        args[#label] as String,
      );
      return Function.apply(_real.updateNode, const [], args);
    }
    return Function.apply(
      _real.updateCustomAction,
      invocation.positionalArguments,
      args,
    );
  }

  @override
  ui.SemanticsUpdate build() {
    _mirror.commit(_step);
    return _real.build();
  }
}

class _Binding extends AutomatedTestWidgetsFlutterBinding {
  @override
  ui.SemanticsUpdateBuilder createSemanticsUpdateBuilder() => _Builder();
}

class _Summary extends Mock implements GetHomeSummary {}

class _Video extends MockCubit<VideoPlayerState> implements VideoPlayerCubit {}

class _Lesson extends MockCubit<TopicDetail?> implements VideoLessonCubit {}

class _Engine extends Mock implements VideoEngine, SurfaceVideoEngine {
  @override
  final ValueListenable<VideoPlayerController?> surface = ValueNotifier(null);
}

Future<void> _frames(WidgetTester tester, String step) async {
  for (var i = 0; i < 80; i++) {
    _step = '$step frame $i';
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  _Binding();

  setUpAll(() async {
    await preloadDeferredModules();
    await preloadDeferredRoutes();
  });

  testWidgets(
    'SEC-13: Windows semantics updates stay valid for the player sliders, '
    'into and out of full screen',
    (tester) async {
      final states = StreamController<VideoPlayerState>.broadcast();
      addTearDown(states.close);
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      _mirror = _AxMirror();
      final semantics = tester.ensureSemantics();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 800);
      addTearDown(tester.view.reset);

      getIt
        ..registerSingleton<Captcha>(const NoCaptcha())
        ..registerFactory<HomeCubit>(() {
          final summary = _Summary();
          when(summary.call).thenAnswer(
            (_) async => const Success(
              HomeReady(
                firstName: 'Sara',
                courseTitle: 'SAT Math',
                unitTitle: 'Algebra',
                topic: ContinueTopic(
                  topicId: 't1',
                  slug: 'linear',
                  title: 'Linear equations',
                  unitTitle: 'Algebra',
                ),
                topicSortLabel: '1.1',
                step: VideoStep(
                  TopicVideo(
                    assetId: 'v1',
                    title: 'Intro',
                    durationS: 600,
                    provider: VideoProvider.r2Hls,
                    pct: 0,
                    lastPositionS: 0,
                  ),
                ),
                firstRun: true,
                passed: 0,
                total: 40,
                expiry: null,
              ),
            ),
          );
          return HomeCubit(summary);
        })
        ..registerFactory<VideoPlayerCubit>(() {
          final cubit = _Video();
          whenListen(
            cubit,
            states.stream,
            initialState: const VideoPlayerLoading(),
          );
          when(() => cubit.engine).thenReturn(_Engine());
          when(() => cubit.load(any())).thenAnswer((_) async {});
          when(cubit.close).thenAnswer((_) async {});
          return cubit;
        })
        ..registerFactory<VideoLessonCubit>(() {
          final lesson = _Lesson();
          whenListen(
            lesson,
            const Stream<TopicDetail?>.empty(),
          );
          when(() => lesson.load(any())).thenAnswer((_) async {});
          when(lesson.close).thenAnswer((_) async {});
          return lesson;
        });
      await registerFakeCourseMapCubit();
      addTearDown(getIt.reset);

      final auth = auth_screens.mockCubit(
        const AuthSignedIn(AppUser(id: 'u1', email: 'email')),
      );
      final refresh = ValueNotifier(0);
      final router = createRouter(auth: auth, refresh: refresh);
      final app = BlocProvider<AuthCubit>.value(
        value: auth,
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      );

      _step = 'boot';
      await tester.pumpWidget(app);
      await _frames(tester, 'home');
      await tester.tap(find.text('Start topic 1.1'));
      await _frames(tester, 'start topic');
      VideoPlayerReady ready({
        bool fullscreen = false,
        EngineStatus status = EngineStatus.paused,
      }) => VideoPlayerReady(
        playback: HlsPlayback(
          hlsUrl: 'https://example.test/master.m3u8',
          expiresAt: DateTime.utc(2027),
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
        done: false,
        watermarkMoveS: 7,
      );
      // The grant is a network call: the page renders loading first.
      states.add(ready());
      await _frames(tester, 'video ready');
      expect(find.byType(Slider), findsNWidgets(2));
      states.add(ready(fullscreen: true));
      await _frames(tester, 'enter full screen');
      expect(find.byType(Slider), findsNWidgets(2));
      states.add(ready());
      await _frames(tester, 'leave full screen');
      // Again while playing: with semantics on, the controls stay up.
      states.add(ready(fullscreen: true, status: EngineStatus.playing));
      await _frames(tester, 'enter playing');
      await tester.pump(const Duration(seconds: 3));
      await _frames(tester, 'controls after the fade time');
      states.add(ready(status: EngineStatus.playing));
      await _frames(tester, 'leave playing');
      expect(find.byType(Slider), findsNWidgets(2));

      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
      refresh.dispose();
      semantics.dispose();
      debugDefaultTargetPlatformOverride = null;
      expect(_mirror.errors, isEmpty);
    },
  );
}
