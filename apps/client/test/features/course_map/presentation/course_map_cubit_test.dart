import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/course_map/domain/repositories/course_map_repository.dart';
import 'package:sat_east_client/features/course_map/domain/usecases/get_course_map_overview.dart';
import 'package:sat_east_client/features/course_map/presentation/cubit/course_map_cubit.dart';
import 'package:sat_east_client/features/course_map/presentation/cubit/course_map_state.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/repositories/topic_repository.dart';

import '../../topic/domain/current_step_test.dart' as fixtures;

class _MockRepo extends Mock implements CourseMapRepository {}

class _MockTopics extends Mock implements TopicRepository {}

const _map = CourseMap(
  courseId: 'c1',
  slug: 'sat-math',
  title: 'SAT Math',
  continueTopic: null,
  units: [],
);

const _continue = ContinueTopic(
  topicId: 't1',
  slug: 'linear',
  title: 'Linear',
  unitTitle: 'Algebra',
);

void main() {
  late _MockRepo repo;
  late _MockTopics topics;
  CourseMapCubit cubitOf(_MockRepo repo) =>
      CourseMapCubit(GetCourseMapOverview(repo, topics));
  test('CRS-06: course map cubit loads by slug from the route query', () async {
    final slug = Uri.parse(
      '/courses?course=est-math',
    ).queryParameters['course'];
    when(
      () => repo.getCourseMap(slug: slug),
    ).thenAnswer((_) async => const Success(_map));
    final cubit = cubitOf(repo);
    addTearDown(cubit.close);
    await cubit.load(slug: slug);
    await cubit.retry();
    verify(() => repo.getCourseMap(slug: 'est-math')).called(2);
    expect(cubit.state, const CourseMapLoaded(_map));
  });

  setUp(() {
    repo = _MockRepo();
    topics = _MockTopics();
  });

  for (final (name, result, expected)
      in <(String, Result<CourseMap>, List<CourseMapState>)>[
        ('success', const Success(_map), const [CourseMapLoaded(_map)]),
        (
          'access ended',
          const Failure(AppError(ErrorCodes.accessExpired)),
          const [CourseMapFailed(AppError(ErrorCodes.accessExpired))],
        ),
        ('offline', const Failure(AppError(ErrorCodes.network)), const []),
      ]) {
    test('LRN-01: refresh skips loading, same slug ($name)', () async {
      Result<CourseMap> answer = const Failure(
        AppError(ErrorCodes.notEnrolled),
      );
      when(
        () => repo.getCourseMap(slug: 'est-math'),
      ).thenAnswer((_) async => answer);
      final cubit = cubitOf(repo);
      addTearDown(cubit.close);
      await cubit.load(slug: 'est-math');
      final states = <CourseMapState>[];
      final subscription = cubit.stream.listen(states.add);
      addTearDown(subscription.cancel);
      answer = result;

      await cubit.refresh();
      await pumpEventQueue();

      expect(states, expected);
    });
  }

  for (final name in [
    'reload_marks_newly_unlocked_topic',
    'first_load_marks_nothing',
    'acknowledge_clears',
  ]) {
    test(name, () async {
      CourseMap map(TopicStatus status) => CourseMap(
        courseId: 'c1',
        slug: 'sat',
        title: 'SAT',
        continueTopic: null,
        units: [
          MapUnit(
            title: 'Algebra',
            topics: [
              MapTopic(
                id: 't1',
                slug: 'linear',
                title: 'Linear',
                sortLabel: '1.1',
                isFreePreview: false,
                status: status,
                lockReason: null,
              ),
            ],
          ),
        ],
      );
      var current = map(
        name == 'first_load_marks_nothing'
            ? TopicStatus.open
            : TopicStatus.locked,
      );
      when(() => repo.getCourseMap()).thenAnswer((_) async => Success(current));
      final cubit = cubitOf(repo);
      addTearDown(cubit.close);
      await cubit.load();
      if (name == 'first_load_marks_nothing') {
        expect((cubit.state as CourseMapLoaded).justUnlocked, isEmpty);
        return;
      }
      current = map(TopicStatus.open);
      await cubit.load();
      expect((cubit.state as CourseMapLoaded).justUnlocked, {'t1'});
      if (name == 'acknowledge_clears') {
        cubit.acknowledgeUnlock();
        expect((cubit.state as CourseMapLoaded).justUnlocked, isEmpty);
        cubit.acknowledgeUnlock();
        await cubit.load();
        expect((cubit.state as CourseMapLoaded).justUnlocked, isEmpty);
      }
    });
  }

  test('acknowledge_without_loaded_unlock_is_safe', () async {
    final cubit = cubitOf(repo)..acknowledgeUnlock();
    expect(cubit.state, const CourseMapLoading());
    when(
      () => repo.getCourseMap(),
    ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
    await cubit.load();
    cubit.acknowledgeUnlock();
    expect(cubit.state, const CourseMapFailed(AppError(ErrorCodes.network)));
    await cubit.close();
    cubit.acknowledgeUnlock();
  });

  test('L-1: latest overlapping refresh wins over a stale failure', () async {
    final older = Completer<Result<CourseMap>>();
    final newer = Completer<Result<CourseMap>>();
    var calls = 0;
    when(() => repo.getCourseMap()).thenAnswer(
      (_) => calls++ == 0 ? older.future : newer.future,
    );
    final cubit = cubitOf(repo);
    addTearDown(cubit.close);
    final first = cubit.load();
    final second = cubit.load();
    newer.complete(const Success(_map));
    await second;
    older.complete(const Failure(AppError(ErrorCodes.network)));
    await first;
    expect(cubit.state, const CourseMapLoaded(_map));
  });

  test(
    'L-1: refresh keeps loaded content while the request is pending',
    () async {
      final pending = Completer<Result<CourseMap>>();
      var calls = 0;
      when(() => repo.getCourseMap()).thenAnswer(
        (_) =>
            calls++ == 0 ? Future.value(const Success(_map)) : pending.future,
      );
      final cubit = cubitOf(repo);
      addTearDown(cubit.close);
      await cubit.load();
      final refresh = cubit.load();
      final duringRefresh = cubit.state;
      pending.complete(const Success(_map));
      await refresh;
      expect(duringRefresh, const CourseMapLoaded(_map));
      expect(cubit.state, const CourseMapLoaded(_map));
    },
  );

  test(
    'L-1: refresh failure is explicit after preserving loaded content',
    () async {
      var calls = 0;
      when(() => repo.getCourseMap()).thenAnswer(
        (_) async => calls++ == 0
            ? const Success(_map)
            : const Failure(AppError(ErrorCodes.network)),
      );
      final cubit = cubitOf(repo);
      addTearDown(cubit.close);
      await cubit.load();
      await cubit.load();
      expect(cubit.state, const CourseMapFailed(AppError(ErrorCodes.network)));
    },
  );

  blocTest<CourseMapCubit, CourseMapState>(
    'L-1: load success emits Loading then Loaded',
    build: () {
      when(
        () => repo.getCourseMap(),
      ).thenAnswer((_) async => const Success(_map));
      return cubitOf(repo);
    },
    act: (c) => c.load(),
    expect: () => [const CourseMapLoading(), const CourseMapLoaded(_map)],
  );

  for (final code in [
    ErrorCodes.notEnrolled,
    ErrorCodes.accessExpired,
    ErrorCodes.network,
  ]) {
    blocTest<CourseMapCubit, CourseMapState>(
      'L-1: load failing with $code emits Loading then Failed',
      build: () {
        when(
          () => repo.getCourseMap(),
        ).thenAnswer((_) async => Failure(AppError(code)));
        return cubitOf(repo);
      },
      act: (c) => c.load(),
      expect: () => [
        const CourseMapLoading(),
        CourseMapFailed(AppError(code)),
      ],
    );
  }

  blocTest<CourseMapCubit, CourseMapState>(
    'L-1: retry after a failure loads the map',
    build: () {
      var calls = 0;
      when(() => repo.getCourseMap()).thenAnswer(
        (_) async => calls++ == 0
            ? const Failure(AppError(ErrorCodes.network))
            : const Success(_map),
      );
      return cubitOf(repo);
    },
    act: (c) async {
      await c.load();
      await c.retry();
    },
    expect: () => [
      const CourseMapLoading(),
      const CourseMapFailed(AppError(ErrorCodes.network)),
      const CourseMapLoading(),
      const CourseMapLoaded(_map),
    ],
  );

  test(
    'L-1: closing during an in-flight load emits nothing after close',
    () async {
      final completer = Completer<Result<CourseMap>>();
      when(() => repo.getCourseMap()).thenAnswer((_) => completer.future);
      final cubit = cubitOf(repo);
      final emitted = <CourseMapState>[];
      final sub = cubit.stream.listen(emitted.add);

      final pending = cubit.load();
      await cubit.close();
      completer.complete(const Success(_map));
      await pending;
      await sub.cancel();

      expect(emitted.whereType<CourseMapLoaded>(), isEmpty);
    },
  );

  group('LRN-01: current step', () {
    const map = CourseMap(
      courseId: 'c1',
      slug: 'sat-math',
      title: 'SAT Math',
      continueTopic: _continue,
      units: [
        MapUnit(
          title: 'Algebra',
          topics: [
            MapTopic(
              id: 't1',
              slug: 'linear',
              title: 'Linear',
              sortLabel: '1.1',
              isFreePreview: false,
              status: TopicStatus.open,
              lockReason: null,
            ),
          ],
        ),
      ],
    );

    blocTest<CourseMapCubit, CourseMapState>(
      'load carries the continue topic step',
      build: () {
        when(
          () => repo.getCourseMap(),
        ).thenAnswer((_) async => const Success(map));
        when(
          () => topics.getTopic('t1'),
        ).thenAnswer((_) async => Success(fixtures.topic(count: 6, min: 10)));
        return cubitOf(repo);
      },
      act: (c) => c.load(),
      expect: () => [
        const CourseMapLoading(),
        const CourseMapLoaded(
          map,
          step: PracticeStep(
            6,
            10,
            steps: [TopicStepKind.practice, TopicStepKind.quiz],
          ),
        ),
      ],
    );

    blocTest<CourseMapCubit, CourseMapState>(
      'a failed topic read still loads the map without a step',
      build: () {
        when(
          () => repo.getCourseMap(),
        ).thenAnswer((_) async => const Success(map));
        when(
          () => topics.getTopic('t1'),
        ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
        return cubitOf(repo);
      },
      act: (c) => c.load(),
      expect: () => [const CourseMapLoading(), const CourseMapLoaded(map)],
    );

    test('acknowledgeUnlock keeps the step', () async {
      CourseMap withStatus(TopicStatus status) => CourseMap(
        courseId: map.courseId,
        slug: map.slug,
        title: map.title,
        continueTopic: _continue,
        units: [
          MapUnit(
            title: 'Algebra',
            topics: [
              MapTopic(
                id: 't1',
                slug: 'linear',
                title: 'Linear',
                sortLabel: '1.1',
                isFreePreview: false,
                status: status,
                lockReason: null,
              ),
            ],
          ),
        ],
      );
      var current = withStatus(TopicStatus.locked);
      when(() => repo.getCourseMap()).thenAnswer((_) async => Success(current));
      when(
        () => topics.getTopic('t1'),
      ).thenAnswer((_) async => Success(fixtures.topic(count: 6, min: 10)));
      final cubit = cubitOf(repo);
      addTearDown(cubit.close);
      await cubit.load();
      current = withStatus(TopicStatus.open);
      await cubit.load();
      expect((cubit.state as CourseMapLoaded).justUnlocked, {'t1'});
      cubit.acknowledgeUnlock();
      expect(
        cubit.state,
        CourseMapLoaded(
          current,
          step: const PracticeStep(
            6,
            10,
            steps: [TopicStepKind.practice, TopicStepKind.quiz],
          ),
        ),
      );
    });
  });
}
