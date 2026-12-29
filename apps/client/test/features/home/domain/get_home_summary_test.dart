import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_enrollment.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_profile.dart';
import 'package:sat_east_client/features/auth/domain/repositories/auth_repository.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/course_map/domain/repositories/course_map_repository.dart';
import 'package:sat_east_client/features/home/domain/entities/home_summary.dart';
import 'package:sat_east_client/features/home/domain/repositories/home_mock_repository.dart';
import 'package:sat_east_client/features/home/domain/repositories/home_settings_repository.dart';
import 'package:sat_east_client/features/home/domain/usecases/get_home_summary.dart';
import 'package:sat_east_client/features/skills/domain/entities/skills_overview.dart';
import 'package:sat_east_client/features/skills/domain/repositories/skills_repository.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart'
    show TopicDetail;
import 'package:sat_east_client/features/topic/domain/repositories/topic_repository.dart';

import '../../topic/domain/current_step_test.dart' as fixtures;

class _MapRepository extends Mock implements CourseMapRepository {}

class _TopicRepository extends Mock implements TopicRepository {}

class _AuthRepository extends Mock implements AuthRepository {}

class _SettingsRepository extends Mock implements HomeSettingsRepository {}

class _SkillsRepository extends Mock implements SkillsRepository {}

class _MockRepository extends Mock implements HomeMockRepository {}

SkillsOverview _overview({
  SkillsSummary summary = const SkillsSummary(
    solved: 10,
    total: 100,
    gradedAnswers: 40,
    recentAnswers: 31,
    recentCorrect: 18,
    recentWindowDays: 7,
  ),
  List<WeakSkill> weak = const [
    WeakSkill(
      code: 'ALG-2',
      name: 'Systems of equations',
      mastery: 30,
      topicId: 'systems-id',
      topicTitle: 'Systems',
    ),
    WeakSkill(
      code: 'ALG-1',
      name: 'Linear functions',
      mastery: 40,
      topicId: 'linear-id',
      topicTitle: 'Linear',
    ),
  ],
  List<SkillMastery> skills = const [
    SkillMastery(
      code: 'ALG-1',
      name: 'Linear functions',
      domain: 'Algebra',
      mastery: 40,
      attempts: 10,
      band: MasteryBand.weak,
      correct: 6,
    ),
    SkillMastery(
      code: 'ALG-2',
      name: 'Systems of equations',
      domain: 'Algebra',
      mastery: 30,
      attempts: 12,
      band: MasteryBand.weak,
      correct: 5,
    ),
  ],
}) => SkillsOverview(
  summary: summary,
  skills: skills,
  weak: weak,
  trend: const [],
  topics: const [],
);

const _continue = ContinueTopic(
  topicId: 'topic-id',
  slug: 'linear',
  title: 'Linear equations',
  unitTitle: 'Algebra',
);
const _open = MapTopic(
  id: 'topic-id',
  slug: 'linear',
  title: 'Linear equations',
  sortLabel: '1.2',
  isFreePreview: false,
  status: TopicStatus.open,
  lockReason: null,
);
const _locked = MapTopic(
  id: 'next-id',
  slug: 'quadratics',
  title: 'Quadratics',
  sortLabel: '1.3',
  isFreePreview: false,
  status: TopicStatus.locked,
  lockReason: PreviousQuiz('Linear equations'),
);
const _completed = MapTopic(
  id: 'done',
  slug: 'done',
  title: 'Basics',
  sortLabel: '1.1',
  isFreePreview: false,
  status: TopicStatus.completed,
  lockReason: null,
);
CourseMap _map({
  ContinueTopic? next = _continue,
  CourseAccess access = CourseAccess.full,
  List<MapTopic> topics = const [_completed, _open],
}) => CourseMap(
  courseId: 'sat-id',
  slug: 'sat',
  title: 'SAT Math',
  continueTopic: next,
  units: [MapUnit(title: 'Algebra', topics: topics)],
  access: access,
);
final _now = DateTime.utc(2026, 11, 2);
MyEnrollment _enrollment(String courseId, int days) => MyEnrollment(
  courseId: courseId,
  courseTitle: 'SAT Math',
  targetTestDate: null,
  expiresAt: _now.add(Duration(days: days)),
  isExpired: days <= 0,
);

void main() {
  late _MapRepository maps;
  late _TopicRepository topics;
  late _AuthRepository auth;
  late _SettingsRepository settings;
  late _SkillsRepository skills;
  late _MockRepository mocks;
  late GetHomeSummary getSummary;
  setUp(() {
    maps = _MapRepository();
    topics = _TopicRepository();
    auth = _AuthRepository();
    settings = _SettingsRepository();
    skills = _SkillsRepository();
    mocks = _MockRepository();
    when(
      () => mocks.activeGroup('sat-id'),
    ).thenAnswer((_) async => const Success(null));
    getSummary = GetHomeSummary(
      maps,
      topics,
      auth,
      settings,
      skills,
      mocks,
      () => _now,
    );
    when(
      () => skills.load('sat-id'),
    ).thenAnswer((_) async => Success(_overview()));
    when(() => maps.getCourseMap()).thenAnswer((_) async => Success(_map()));
    when(
      () => topics.getTopic('topic-id'),
    ).thenAnswer((_) async => Success(fixtures.topic(count: 3)));
    when(() => auth.getMyProfile()).thenAnswer(
      (_) async => const Success(
        MyProfile(
          fullName: 'Abdelrahman Elmenshawy',
          email: 'student@example.com',
        ),
      ),
    );
    when(
      () => auth.listMyEnrollments(),
    ).thenAnswer((_) async => Success([_enrollment('sat-id', 9)]));
    when(
      () => settings.expiryWarnDays(),
    ).thenAnswer((_) async => const Success(14));
  });
  Future<HomeSummary> load() async =>
      (await getSummary() as Success<HomeSummary>).value;
  Future<HomeReady> ready() async => await load() as HomeReady;

  test('LRN-07: ready with step and counts', () async {
    final summary = await ready();
    expect(summary.courseTitle, 'SAT Math');
    expect(summary.unitTitle, 'Algebra');
    expect(summary.topic, _continue);
    expect(summary.topicSortLabel, '1.2');
    expect(
      summary.step,
      const PracticeStep(
        3,
        5,
        steps: [TopicStepKind.practice, TopicStepKind.quiz],
      ),
    );
    expect(summary.passed, 1);
    expect(summary.total, 2);
    expect(summary.firstRun, false);
  });
  test('LRN-07: first run', () async {
    when(
      () => maps.getCourseMap(),
    ).thenAnswer((_) async => Success(_map(topics: [_open])));
    when(() => topics.getTopic('topic-id')).thenAnswer(
      (_) async => Success(
        fixtures.topic(
          videos: [fixtures.video('first', 0), fixtures.video('second', 0)],
          videoDone: false,
        ),
      ),
    );
    expect((await ready()).firstRun, true);
  });
  test('LRN-07: watched video is not first run', () async {
    when(
      () => maps.getCourseMap(),
    ).thenAnswer((_) async => Success(_map(topics: [_open])));
    when(() => topics.getTopic('topic-id')).thenAnswer(
      (_) async => Success(
        fixtures.topic(videos: [fixtures.video('first', 1)], videoDone: false),
      ),
    );
    expect((await ready()).firstRun, false);
  });
  test('LRN-07: finished when no continue topic', () async {
    when(
      () => maps.getCourseMap(),
    ).thenAnswer((_) async => Success(_map(next: null, topics: [_completed])));
    final summary = await load() as HomeFinished;
    expect(summary.firstName, 'Abdelrahman');
    expect(summary.courseTitle, 'SAT Math');
    expect(summary.total, 1);
    verifyNever(() => topics.getTopic(any()));
  });
  test('LRN-07: not_enrolled -> HomeNotEnrolled', () async {
    when(
      () => maps.getCourseMap(),
    ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.notEnrolled)));
    expect(await load(), const HomeNotEnrolled('Abdelrahman'));
  });
  test('LRN-07: preview access -> HomeNotEnrolled', () async {
    when(
      () => maps.getCourseMap(),
    ).thenAnswer((_) async => Success(_map(access: CourseAccess.preview)));
    expect(await load(), const HomeNotEnrolled('Abdelrahman'));
    verifyNever(() => topics.getTopic(any()));
  });
  test('LRN-07: access_expired -> HomeExpired', () async {
    when(() => maps.getCourseMap()).thenAnswer(
      (_) async => const Failure(AppError(ErrorCodes.accessExpired)),
    );
    expect(await load(), const HomeExpired('Abdelrahman'));
  });
  test('LRN-07: topic failure -> Failure', () async {
    const error = AppError(ErrorCodes.network);
    when(
      () => topics.getTopic('topic-id'),
    ).thenAnswer((_) async => const Failure(error));
    expect((await getSummary() as Failure).error, same(error));
  });
  test('LRN-07: map failure -> Failure', () async {
    const error = AppError(ErrorCodes.network);
    when(
      () => maps.getCourseMap(),
    ).thenAnswer((_) async => const Failure(error));
    expect((await getSummary() as Failure).error, same(error));
  });
  test('LRN-07: profile failure -> Failure', () async {
    const error = AppError(ErrorCodes.network);
    when(
      () => auth.getMyProfile(),
    ).thenAnswer((_) async => const Failure(error));
    expect((await getSummary() as Failure).error, same(error));
  });
  test('LRN-07: expiry banner when 9 days left and warn 14', () async {
    expect(
      (await ready()).expiry,
      ExpiryWarning(9, _now.add(const Duration(days: 9))),
    );
  });
  test('LRN-07: no banner at exactly 14 days', () async {
    when(
      () => auth.listMyEnrollments(),
    ).thenAnswer((_) async => Success([_enrollment('sat-id', 14)]));
    expect((await ready()).expiry, isNull);
  });
  test('LRN-07: banner uses enrolment matching course id', () async {
    when(() => auth.listMyEnrollments()).thenAnswer(
      (_) async =>
          Success([_enrollment('est-id', 2), _enrollment('sat-id', 9)]),
    );
    expect((await ready()).expiry!.daysLeft, 9);
  });
  test('LRN-07: no matching enrolment means no banner', () async {
    when(
      () => auth.listMyEnrollments(),
    ).thenAnswer((_) async => Success([_enrollment('est-id', 2)]));
    expect((await ready()).expiry, isNull);
  });
  test('LRN-07: settings failure -> no banner, still ready', () async {
    when(
      () => settings.expiryWarnDays(),
    ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
    expect((await ready()).expiry, isNull);
  });
  test('LRN-07: enrollment failure -> no banner, still ready', () async {
    when(
      () => auth.listMyEnrollments(),
    ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
    expect((await ready()).expiry, isNull);
  });
  for (final days in [-1, 0, 15]) {
    test('LRN-07: no banner with $days days left', () async {
      when(
        () => auth.listMyEnrollments(),
      ).thenAnswer((_) async => Success([_enrollment('sat-id', days)]));
      expect((await ready()).expiry, isNull);
    });
  }
  test(
    "LRN-07: first name from 'Abdelrahman Elmenshawy' is 'Abdelrahman'",
    () async {
      expect((await ready()).firstName, 'Abdelrahman');
    },
  );
  for (final (name, expected) in [
    ('  Abdelrahman \t Elmenshawy  ', 'Abdelrahman'),
    ('  ', ''),
  ]) {
    test('LRN-07: first name handles whitespace in "$name"', () async {
      when(
        () => auth.getMyProfile(),
      ).thenAnswer((_) async => Success(MyProfile(fullName: name, email: '')));
      expect((await ready()).firstName, expected);
    });
  }
  group('LRN-01: recent stats, focus skill and next topic', () {
    test('maps recent answers and the weakest skill', () async {
      final summary = await ready();
      expect(
        summary.recent,
        const HomeRecentStats(answers: 31, correct: 18, windowDays: 7),
      );
      expect(summary.recent!.accuracyPct, 58);
      expect(
        summary.focus,
        const HomeFocusSkill(
          name: 'Systems of equations',
          missed: 7,
          attempts: 12,
          topicId: 'systems-id',
        ),
      );
    });
    test('empty week has no accuracy', () async {
      when(() => skills.load('sat-id')).thenAnswer(
        (_) async => Success(
          _overview(
            summary: const SkillsSummary(
              solved: 0,
              total: 10,
              gradedAnswers: 0,
              recentWindowDays: 7,
            ),
          ),
        ),
      );
      final summary = await ready();
      expect(summary.recent!.answers, 0);
      expect(summary.recent!.accuracyPct, isNull);
    });
    test('no weak skill means no focus', () async {
      when(
        () => skills.load('sat-id'),
      ).thenAnswer((_) async => Success(_overview(weak: const [])));
      final summary = await ready();
      expect(summary.focus, isNull);
      expect(summary.recent, isNotNull);
    });
    test('weak skill missing from skills list means no focus', () async {
      when(
        () => skills.load('sat-id'),
      ).thenAnswer((_) async => Success(_overview(skills: const [])));
      expect((await ready()).focus, isNull);
    });
    test('skills failure degrades home without failing it', () async {
      when(
        () => skills.load('sat-id'),
      ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
      final summary = await ready();
      expect(summary.recent, isNull);
      expect(summary.focus, isNull);
      expect(
        summary.step,
        const PracticeStep(
          3,
          5,
          steps: [TopicStepKind.practice, TopicStepKind.quiz],
        ),
      );
      expect(summary.expiry, isNotNull);
    });
    test('next topic is the one locked behind the current quiz', () async {
      when(() => maps.getCourseMap()).thenAnswer(
        (_) async => Success(_map(topics: [_completed, _open, _locked])),
      );
      expect((await ready()).nextTopicTitle, 'Quadratics');
    });
    test('no next topic when nothing is locked behind this quiz', () async {
      expect((await ready()).nextTopicTitle, isNull);
    });
  });
  group('MCK-01: running mock', () {
    void running() => when(
      () => mocks.activeGroup('sat-id'),
    ).thenAnswer((_) async => const Success('group-id'));
    void finishedCourse() => when(
      () => maps.getCourseMap(),
    ).thenAnswer((_) async => Success(_map(next: null, topics: [_completed])));

    test('ready carries the running group', () async {
      running();
      expect((await ready()).runningMockGroupId, 'group-id');
    });
    test('finished carries the running group', () async {
      running();
      finishedCourse();
      expect(
        (await load() as HomeFinished).runningMockGroupId,
        'group-id',
      );
    });
    test('nothing running means null', () async {
      expect((await ready()).runningMockGroupId, isNull);
    });
    test('a failure is hidden on ready', () async {
      when(
        () => mocks.activeGroup('sat-id'),
      ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
      final summary = await ready();
      expect(summary.runningMockGroupId, isNull);
      expect(summary.expiry, isNotNull);
    });
    test('a failure is hidden on finished', () async {
      finishedCourse();
      when(
        () => mocks.activeGroup('sat-id'),
      ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.internal)));
      expect((await load() as HomeFinished).runningMockGroupId, isNull);
    });
    test('is asked without waiting for the other calls', () async {
      final topic = Completer<Result<TopicDetail>>();
      when(() => topics.getTopic('topic-id')).thenAnswer((_) => topic.future);
      final result = getSummary();
      await pumpEventQueue();
      verify(() => mocks.activeGroup('sat-id')).called(1);
      topic.complete(Success(fixtures.topic(count: 3)));
      expect(await result, isA<Success<HomeSummary>>());
    });
    for (final (name, mapResult) in <(String, Result<CourseMap>)>[
      ('preview', Success(_map(access: CourseAccess.preview))),
      ('not enrolled', const Failure(AppError(ErrorCodes.notEnrolled))),
      ('expired', const Failure(AppError(ErrorCodes.accessExpired))),
    ]) {
      test('is not asked for a $name student', () async {
        when(() => maps.getCourseMap()).thenAnswer((_) async => mapResult);
        await load();
        verifyNever(() => mocks.activeGroup(any()));
      });
    }
  });
}
