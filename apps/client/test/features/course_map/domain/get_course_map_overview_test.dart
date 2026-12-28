import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map_overview.dart';
import 'package:sat_east_client/features/course_map/domain/repositories/course_map_repository.dart';
import 'package:sat_east_client/features/course_map/domain/usecases/get_course_map_overview.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/repositories/topic_repository.dart';

import '../../topic/domain/current_step_test.dart' as fixtures;

class _MapRepository extends Mock implements CourseMapRepository {}

class _TopicRepository extends Mock implements TopicRepository {}

const _continue = ContinueTopic(
  topicId: 'topic-id',
  slug: 'linear',
  title: 'Linear equations',
  unitTitle: 'Algebra',
);

CourseMap _map({
  ContinueTopic? continueTopic = _continue,
  CourseAccess access = CourseAccess.full,
}) => CourseMap(
  courseId: 'c1',
  slug: 'sat-math',
  title: 'SAT Math',
  continueTopic: continueTopic,
  units: const [],
  access: access,
);

Matcher _success(CourseMapOverview overview) =>
    isA<Success<CourseMapOverview>>().having(
      (success) => success.value,
      'value',
      overview,
    );

void main() {
  late _MapRepository maps;
  late _TopicRepository topics;
  late GetCourseMapOverview getOverview;

  setUp(() {
    maps = _MapRepository();
    topics = _TopicRepository();
    getOverview = GetCourseMapOverview(maps, topics);
  });

  test('LRN-01: map with a continue topic carries its current step', () async {
    final map = _map();
    when(
      () => maps.getCourseMap(slug: 'sat-math'),
    ).thenAnswer((_) async => Success(map));
    when(() => topics.getTopic('topic-id')).thenAnswer(
      (_) async => Success(fixtures.topic(count: 6, min: 10)),
    );

    final result = await getOverview(slug: 'sat-math');

    expect(
      result,
      _success(
        CourseMapOverview(
          map: map,
          step: const PracticeStep(
            6,
            10,
            steps: [TopicStepKind.practice, TopicStepKind.quiz],
          ),
        ),
      ),
    );
  });

  test('LRN-01: a preview map never reads the topic', () async {
    final map = _map(access: CourseAccess.preview);
    when(() => maps.getCourseMap()).thenAnswer((_) async => Success(map));

    final result = await getOverview();

    expect(result, _success(CourseMapOverview(map: map)));
    verifyNever(() => topics.getTopic(any()));
  });

  test('staff_preview: a staff map never reads the topic', () async {
    final map = _map(access: CourseAccess.staff);
    when(() => maps.getCourseMap()).thenAnswer((_) async => Success(map));

    final result = await getOverview();

    expect(result, _success(CourseMapOverview(map: map)));
    verifyNever(() => topics.getTopic(any()));
  });

  test('LRN-01: a finished course never reads the topic', () async {
    final map = _map(continueTopic: null);
    when(() => maps.getCourseMap()).thenAnswer((_) async => Success(map));

    final result = await getOverview();

    expect(result, _success(CourseMapOverview(map: map)));
    verifyNever(() => topics.getTopic(any()));
  });

  test(
    'LRN-01: a topic failure still returns the map without a step',
    () async {
      final map = _map();
      when(() => maps.getCourseMap()).thenAnswer((_) async => Success(map));
      when(
        () => topics.getTopic('topic-id'),
      ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));

      final result = await getOverview();

      expect(result, _success(CourseMapOverview(map: map)));
    },
  );

  test('LRN-01: a map failure is returned as is', () async {
    when(
      () => maps.getCourseMap(),
    ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.notEnrolled)));

    final result = await getOverview();

    expect(
      result,
      isA<Failure<CourseMapOverview>>().having(
        (failure) => failure.error,
        'error',
        const AppError(ErrorCodes.notEnrolled),
      ),
    );
    verifyNever(() => topics.getTopic(any()));
  });
}
