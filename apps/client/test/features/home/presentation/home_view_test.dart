import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/home/domain/entities/home_summary.dart';
import 'package:sat_east_client/features/home/presentation/cubit/home_cubit.dart';
import 'package:sat_east_client/features/home/presentation/cubit/home_state.dart';
import 'package:sat_east_client/features/home/presentation/screens/home_screen.dart';
import 'package:sat_east_client/features/home/presentation/widgets/home_hero.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart'
    as topic_detail;
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';

class _HomeCubit extends MockCubit<HomeState> implements HomeCubit {}

const _homework = HomeworkStep(
  TopicHomework(
    state: HomeworkState.inProgress,
    total: 20,
    answered: 8,
    attemptId: 'attempt-id',
  ),
);
const _video = VideoStep(
  TopicVideo(
    assetId: 'video-id',
    title: 'Lesson',
    durationS: 100,
    provider: VideoProvider.r2Hls,
    pct: 0,
    lastPositionS: 0,
  ),
);
const _recent = HomeRecentStats(answers: 31, correct: 18, windowDays: 7);
const _focus = HomeFocusSkill(
  name: 'Systems of equations',
  missed: 7,
  attempts: 12,
  topicId: 'systems-id',
);
HomeReady _ready({
  CurrentStep step = _homework,
  bool firstRun = false,
  ExpiryWarning? expiry,
  String name = 'Abdelrahman',
  HomeRecentStats? recent = _recent,
  HomeFocusSkill? focus = _focus,
  String? nextTopicTitle = 'Quadratics',
  String? runningMock,
}) => HomeReady(
  firstName: name,
  courseTitle: 'SAT Math',
  unitTitle: 'Algebra',
  topic: const ContinueTopic(
    topicId: 'topic-id',
    slug: 'linear',
    title: 'Linear equations',
    unitTitle: 'Algebra',
  ),
  topicSortLabel: '1.2',
  step: step,
  firstRun: firstRun,
  passed: firstRun ? 0 : 9,
  total: 40,
  expiry: expiry,
  recent: recent,
  focus: focus,
  nextTopicTitle: nextTopicTitle,
  runningMockGroupId: runningMock,
);

Future<({GoRouter router, _HomeCubit cubit})> _pump(
  WidgetTester tester,
  HomeState state, {
  double width = 360,
  Brightness brightness = Brightness.light,
  double textScale = 1,
  bool accessApp = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1000);
  addTearDown(tester.view.reset);
  final cubit = _HomeCubit();
  whenListen(cubit, const Stream<HomeState>.empty(), initialState: state);
  when(cubit.retry).thenAnswer((_) async {});
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: BlocProvider<HomeCubit>.value(
            value: cubit,
            child: HomeView(accessApp: accessApp),
          ),
        ),
      ),
      for (final path in [
        '/courses',
        '/activate',
        '/catalogue',
        '/else',
        '/courses/topics/topic-id',
        '/courses/topics/systems-id',
        '/courses/topics/topic-id/video/video-id',
        '/courses/topics/topic-id/video/video-2',
        '/courses/topics/topic-id/notes/note-id',
        '/courses/topics/topic-id/practice',
        '/courses/topics/topic-id/homework',
        '/courses/topics/topic-id/quiz',
        '/mock-exams/run/group-id',
      ])
        GoRoute(
          path: path,
          builder: (_, _) => Scaffold(body: Text('route:$path')),
        ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(
      theme: brightness == Brightness.light
          ? AppTheme.light()
          : AppTheme.dark(),
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (router: router, cubit: cubit);
}

void main() {
  test('LRN-07: step action explicitly marks topic fallbacks', () {
    for (final (quiz, opensTopic) in <(QuizStatus, bool)>[
      (const QuizAvailable(), false),
      (const QuizInProgress(attemptId: 'a'), false),
      (QuizCooldown(availableAt: DateTime.utc(2026, 11, 3)), true),
      (const QuizPracticeNeeded(count: 0, min: 5), true),
      (const QuizHomeworkNeeded(), true),
      (const QuizReviewNeeded(), true),
    ]) {
      final action = homeStepAction(QuizStep(quiz), 'topic-id');
      expect(action.opensTopic, opensTopic);
      expect(action.button, opensTopic ? 'Open topic' : 'Continue quiz');
    }
    for (final (step, label) in <(CurrentStep, String)>[
      (_video, 'Continue video'),
      (
        const NotesStep(TopicNote(assetId: 'note-id', title: 'Notes')),
        'Continue notes',
      ),
      (const PracticeStep(3, 5), 'Continue practice'),
      (_homework, 'Continue homework'),
    ]) {
      final action = homeStepAction(step, 'topic-id');
      expect(action.opensTopic, isFalse);
      expect(action.button, label);
    }
  });
  testWidgets('LRN-07: loading shows skeleton', (tester) async {
    await _pump(tester, const HomeLoading());
    expect(find.byType(AppSkeleton), findsOneWidget);
  });
  testWidgets('LRN-07: ready shows greeting step and course counts', (
    tester,
  ) async {
    await _pump(tester, HomeLoaded(_ready()));
    expect(find.text('Hi, Abdelrahman'), findsOneWidget);
    expect(
      find.text('SAT Math \u00b7 Algebra \u00b7 Topic 1.2'),
      findsOneWidget,
    );
    expect(find.text('Linear equations'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 4 of 5 \u00b7 Homework'), findsWidgets);
    expect(find.text('9 of 40 topics passed'), findsOneWidget);
    expect(find.textContaining('Next unlock'), findsNothing);
  });
  testWidgets('LRN-01: stepper leaves out a step the topic does not have', (
    tester,
  ) async {
    final step = currentStepOf(
      const topic_detail.TopicDetail(
        id: 'topic-id',
        title: 'Linear equations',
        sortLabel: '1.2',
        status: topic_detail.TopicStatus.open,
        practiceCount: 0,
        practiceMin: 5,
        quiz: QuizPracticeNeeded(count: 0, min: 5),
        homework: TopicHomework(state: HomeworkState.lockedByPractice),
      ),
    );
    await _pump(tester, HomeLoaded(_ready(step: step)));
    expect(find.bySemanticsLabel('Step 1 of 3 \u00b7 Practice'), findsWidgets);
    expect(find.text('Video'), findsNothing);
    expect(find.text('Notes'), findsNothing);
  });
  testWidgets('LRN-07: first run welcomes and starts topic', (tester) async {
    await _pump(tester, HomeLoaded(_ready(step: _video, firstRun: true)));
    expect(find.text('Welcome, Abdelrahman'), findsOneWidget);
    expect(find.text('Start here'), findsNothing);
    expect(find.text('Continue where you left off'), findsNothing);
    await tester.tap(find.text('Start topic 1.2'));
    await tester.pumpAndSettle();
    expect(
      find.text('route:/courses/topics/topic-id/video/video-id'),
      findsOneWidget,
    );
  });
  for (final firstRun in [false, true]) {
    testWidgets('LRN-07: empty name greeting firstRun $firstRun', (
      tester,
    ) async {
      await _pump(
        tester,
        HomeLoaded(_ready(name: '', firstRun: firstRun, step: _video)),
      );
      expect(find.text(firstRun ? 'Welcome' : 'Hi'), findsOneWidget);
    });
  }
  testWidgets('LRN-07: finished shows course completion', (tester) async {
    await _pump(
      tester,
      const HomeLoaded(HomeFinished('Student', 'SAT Math', 40)),
    );
    expect(find.text('You finished SAT Math'), findsOneWidget);
    await tester.tap(find.text('Open contents'));
    await tester.pumpAndSettle();
    expect(find.text('route:/courses'), findsOneWidget);
  });
  testWidgets('PAY-02: web expired offers both browse and activation', (
    tester,
  ) async {
    await _pump(tester, const HomeLoaded(HomeExpired('Student')));
    expect(
      find.text('Your access has ended. Your progress is saved.'),
      findsOneWidget,
    );
    expect(find.text('Browse courses'), findsOneWidget);
    expect(find.text('Enter activation code'), findsOneWidget);
  });
  testWidgets('PAY-02: web expired Browse courses opens the catalogue', (
    tester,
  ) async {
    await _pump(tester, const HomeLoaded(HomeExpired('Student')));
    await tester.tap(find.text('Browse courses'));
    await tester.pumpAndSettle();
    expect(find.text('route:/catalogue'), findsOneWidget);
  });
  testWidgets('PAY-02: web expired activation code opens the form', (
    tester,
  ) async {
    await _pump(tester, const HomeLoaded(HomeExpired('Student')));
    await tester.tap(find.text('Enter activation code'));
    await tester.pumpAndSettle();
    expect(find.text('route:/activate'), findsOneWidget);
  });
  testWidgets('LRN-07: not enrolled offers catalogue', (tester) async {
    await _pump(tester, const HomeLoaded(HomeNotEnrolled('Student')));
    expect(find.text("You're not in a course yet"), findsOneWidget);
    await tester.tap(find.text('Browse courses'));
    await tester.pumpAndSettle();
    expect(find.text('route:/catalogue'), findsOneWidget);
  });
  testWidgets('ACC-02: access app expiry banner has no activation action', (
    tester,
  ) async {
    await _pump(
      tester,
      HomeLoaded(_ready(expiry: ExpiryWarning(9, DateTime(2026, 11, 11)))),
      accessApp: true,
    );
    expect(find.byType(AppBanner), findsOneWidget);
    expect(find.textContaining('access ends in 9 days'), findsOneWidget);
    expect(find.text('Enter activation code'), findsNothing);
  });
  for (final (code, copy) in [
    (ErrorCodes.network, 'Check your connection and try again.'),
    (ErrorCodes.internal, 'Something went wrong. Try again.'),
  ]) {
    testWidgets('LRN-07: failed $code shows safe copy and Retry', (
      tester,
    ) async {
      final result = await _pump(
        tester,
        HomeFailed(AppError(code, 'private diagnostic')),
      );
      expect(find.text(copy), findsOneWidget);
      expect(find.text('private diagnostic'), findsNothing);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      verify(result.cubit.retry).called(1);
    });
  }
  testWidgets('LRN-07: expiry banner shown and activates access', (
    tester,
  ) async {
    final expiry = DateTime(2026, 11, 11);
    await _pump(tester, HomeLoaded(_ready(expiry: ExpiryWarning(9, expiry))));
    final context = tester.element(find.byType(HomeView));
    final date = MaterialLocalizations.of(context).formatMediumDate(expiry);
    expect(
      find.text('Your SAT Math access ends in 9 days, on $date.'),
      findsOneWidget,
    );
    expect(find.byType(AppBanner), findsOneWidget);
    await tester.tap(find.text('Enter activation code'));
    await tester.pumpAndSettle();
    expect(find.text('route:/activate'), findsOneWidget);
  });
  testWidgets('LRN-07: expiry banner uses singular day', (tester) async {
    await _pump(
      tester,
      HomeLoaded(_ready(expiry: ExpiryWarning(1, DateTime(2026, 11, 3)))),
    );
    expect(find.textContaining('access ends in 1 day, on'), findsOneWidget);
  });
  testWidgets('LRN-07: expiry banner hidden without warning', (tester) async {
    await _pump(tester, HomeLoaded(_ready()));
    expect(find.byType(AppBanner), findsNothing);
  });
  testWidgets('LRN-07: homework line shows answered and remaining', (
    tester,
  ) async {
    await _pump(tester, HomeLoaded(_ready()));
    expect(
      find.text('8 of 20 homework questions answered.'),
      findsOneWidget,
    );
  });
  testWidgets('LRN-07: Continue homework navigates to homework route', (
    tester,
  ) async {
    await _pump(tester, HomeLoaded(_ready()));
    await tester.tap(find.text('Continue homework'));
    await tester.pumpAndSettle();
    expect(
      find.text('route:/courses/topics/topic-id/homework'),
      findsOneWidget,
    );
  });
  testWidgets('LRN-07: locked-by-practice homework shows start line', (
    tester,
  ) async {
    await _pump(
      tester,
      HomeLoaded(
        _ready(
          step: const HomeworkStep(
            TopicHomework(state: HomeworkState.lockedByPractice),
          ),
        ),
      ),
    );
    expect(find.text('Homework is ready to start.'), findsOneWidget);
    expect(find.text('0 answered'), findsNothing);
    await tester.tap(find.text('Continue homework'));
    await tester.pumpAndSettle();
    expect(
      find.text('route:/courses/topics/topic-id/homework'),
      findsOneWidget,
    );
  });
  final steps = <(String, CurrentStep, String, String)>[
    ('video', _video, 'Lesson video is ready to watch.', 'video/video-id'),
    (
      'notes',
      const NotesStep(TopicNote(assetId: 'note-id', title: 'Notes')),
      'Notes are ready to read.',
      'notes/note-id',
    ),
    (
      'practice',
      const PracticeStep(3, 5),
      '3 of 5 practice questions done. 2 more open the homework.',
      'practice',
    ),
    (
      'available homework',
      const HomeworkStep(
        TopicHomework(state: HomeworkState.available),
      ),
      'Homework is ready to start.',
      'homework',
    ),
    (
      'available quiz',
      const QuizStep(QuizAvailable()),
      'Quiz is open. Pass it to unlock the next topic.',
      'quiz',
    ),
    (
      'in progress quiz',
      const QuizStep(QuizInProgress(attemptId: 'a')),
      'Quiz in progress. Finish it to pass this topic.',
      'quiz',
    ),
  ];
  testWidgets('LRN-02: Continue opens the first video not yet done', (
    tester,
  ) async {
    const watched = TopicVideo(
      assetId: 'video-id',
      title: 'Watched',
      durationS: 100,
      provider: VideoProvider.r2Hls,
      pct: 92,
      lastPositionS: 92,
      done: true,
    );
    const unwatched = TopicVideo(
      assetId: 'video-2',
      title: 'Unwatched',
      durationS: 100,
      provider: VideoProvider.r2Hls,
      pct: 0,
      lastPositionS: 0,
    );
    final step = currentStepOf(
      const topic_detail.TopicDetail(
        id: 'topic-id',
        title: 'Linear equations',
        sortLabel: '1.2',
        status: topic_detail.TopicStatus.open,
        practiceCount: 0,
        practiceMin: 5,
        quiz: QuizAvailable(),
        videos: [watched, unwatched],
        videoDone: false,
      ),
    );
    expect(
      step,
      const VideoStep(
        unwatched,
        steps: [
          TopicStepKind.video,
          TopicStepKind.practice,
          TopicStepKind.quiz,
        ],
      ),
    );
    await _pump(tester, HomeLoaded(_ready(step: step)));
    await tester.tap(find.text('Continue video'));
    await tester.pumpAndSettle();
    expect(
      find.text('route:/courses/topics/topic-id/video/video-2'),
      findsOneWidget,
    );
  });
  for (final (name, step, line, suffix) in steps) {
    testWidgets('LRN-07: $name copy and route', (tester) async {
      await _pump(tester, HomeLoaded(_ready(step: step)));
      expect(find.text(line), findsOneWidget);
      await tester.tap(find.text('Continue ${suffix.split('/').first}'));
      await tester.pumpAndSettle();
      expect(
        find.text('route:/courses/topics/topic-id/$suffix'),
        findsOneWidget,
      );
    });
  }
  testWidgets('LRN-07: quiz cooldown shows local time and opens topic', (
    tester,
  ) async {
    final instant = DateTime.utc(2026, 11, 3, 15, 30);
    await _pump(
      tester,
      HomeLoaded(_ready(step: QuizStep(QuizCooldown(availableAt: instant)))),
    );
    final context = tester.element(find.byType(HomeView));
    final local = instant.toLocal();
    final l10n = MaterialLocalizations.of(context);
    final time = l10n.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    expect(
      find.text('Quiz opens again at ${l10n.formatMediumDate(local)} $time.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Open topic'));
    await tester.pumpAndSettle();
    expect(find.text('route:/courses/topics/topic-id'), findsOneWidget);
  });
  for (final quiz in [
    const QuizPracticeNeeded(count: 0, min: 5),
    const QuizHomeworkNeeded(),
    const QuizReviewNeeded(),
  ]) {
    testWidgets('LRN-07: ${quiz.runtimeType} opens topic', (tester) async {
      await _pump(tester, HomeLoaded(_ready(step: QuizStep(quiz))));
      await tester.tap(find.widgetWithText(FilledButton, 'Open topic'));
      await tester.pumpAndSettle();
      expect(find.text('route:/courses/topics/topic-id'), findsOneWidget);
    });
  }
  testWidgets('LRN-07: returning home refreshes summary', (tester) async {
    final result = await _pump(tester, HomeLoaded(_ready()));
    unawaited(result.router.push<void>('/else'));
    await tester.pumpAndSettle();
    result.router.pop();
    await tester.pumpAndSettle();
    verify(result.cubit.retry).called(1);
  });
  testWidgets('LRN-07: reselecting home refreshes summary', (tester) async {
    final result = await _pump(tester, HomeLoaded(_ready()));
    result.router.go('/');
    await tester.pumpAndSettle();
    verify(result.cubit.retry).called(1);
  });
  group('LRN-01: ledger, focus row and course progress', () {
    testWidgets('shows answers, accuracy and the focus skill', (tester) async {
      await _pump(tester, HomeLoaded(_ready()));
      expect(find.text('Answered this week'), findsOneWidget);
      expect(find.text('31'), findsOneWidget);
      expect(find.text('Accuracy this week'), findsOneWidget);
      expect(find.text('58%'), findsOneWidget);
      expect(find.text('Systems of equations costs you most'), findsOneWidget);
      expect(
        find.text('7 missed of 12 answers. Practise it.'),
        findsOneWidget,
      );
    });
    testWidgets('focus row opens the skill topic', (tester) async {
      await _pump(tester, HomeLoaded(_ready()));
      final title = find.text('Systems of equations costs you most');
      await tester.ensureVisible(title);
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(find.text('route:/courses/topics/systems-id'), findsOneWidget);
    });
    testWidgets('empty week shows a quiet dash, no fake numbers', (
      tester,
    ) async {
      await _pump(
        tester,
        HomeLoaded(
          _ready(
            recent: const HomeRecentStats(
              answers: 0,
              correct: 0,
              windowDays: 7,
            ),
          ),
        ),
      );
      expect(find.text('—'), findsNWidgets(2));
      expect(find.text('No answers yet this week'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
    });
    testWidgets('a window other than 7 days is named in the labels', (
      tester,
    ) async {
      await _pump(
        tester,
        HomeLoaded(
          _ready(
            recent: const HomeRecentStats(
              answers: 10,
              correct: 5,
              windowDays: 14,
            ),
          ),
        ),
      );
      expect(find.text('Answered in the last 14 days'), findsOneWidget);
      expect(find.text('Accuracy in the last 14 days'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
    });
    testWidgets('no weak skill hides the focus row, ledger stays', (
      tester,
    ) async {
      await _pump(tester, HomeLoaded(_ready(focus: null)));
      expect(find.textContaining('costs you most'), findsNothing);
      expect(find.text('Answered this week'), findsOneWidget);
    });
    testWidgets('skills unavailable hides ledger and focus row', (
      tester,
    ) async {
      await _pump(tester, HomeLoaded(_ready(recent: null, focus: null)));
      expect(find.text('Answered this week'), findsNothing);
      expect(find.text('Accuracy this week'), findsNothing);
      expect(find.textContaining('costs you most'), findsNothing);
      expect(find.text('Linear equations'), findsOneWidget);
      expect(find.text('9 of 40 topics passed'), findsOneWidget);
      await tester.tap(find.text('Continue homework'));
      await tester.pumpAndSettle();
      expect(
        find.text('route:/courses/topics/topic-id/homework'),
        findsOneWidget,
      );
    });
    testWidgets('1280 puts progress and next unlock in the hero', (
      tester,
    ) async {
      await _pump(tester, HomeLoaded(_ready()), width: 1280);
      expect(find.text('9 of 40 topics passed'), findsOneWidget);
      expect(
        find.text('Next unlock: Quadratics, after the Linear equations quiz.'),
        findsOneWidget,
      );
    });
    testWidgets('1280 hides the next unlock line without a next topic', (
      tester,
    ) async {
      await _pump(
        tester,
        HomeLoaded(_ready(nextTopicTitle: null)),
        width: 1280,
      );
      expect(find.text('9 of 40 topics passed'), findsOneWidget);
      expect(find.textContaining('Next unlock'), findsNothing);
    });
  });
  for (final width in [360.0, 1280.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('LRN-07: no overflow at $width ${brightness.name}', (
        tester,
      ) async {
        await _pump(
          tester,
          HomeLoaded(_ready(expiry: ExpiryWarning(9, DateTime(2026, 11, 11)))),
          width: width,
          brightness: brightness,
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
  group('MCK-01: running mock banner', () {
    const message =
        'Your mock exam is still in progress. Its clock keeps running.';
    HomeSummary finished(String? group) => HomeFinished(
      'Student',
      'SAT Math',
      40,
      runningMockGroupId: group,
    );
    final summaries = <String, HomeSummary Function(String?)>{
      'ready': (group) => _ready(runningMock: group),
      'finished': finished,
    };
    for (final MapEntry(key: name, value: summary) in summaries.entries) {
      for (final accessApp in [false, true]) {
        testWidgets('$name shows it and resumes, access app $accessApp', (
          tester,
        ) async {
          await _pump(
            tester,
            HomeLoaded(summary('group-id')),
            accessApp: accessApp,
          );
          expect(find.text(message), findsOneWidget);
          expect(
            tester.widget<AppBanner>(find.byType(AppBanner)).kind,
            AppBannerKind.warning,
          );
          await tester.tap(find.text('Resume'));
          await tester.pumpAndSettle();
          expect(find.text('route:/mock-exams/run/group-id'), findsOneWidget);
        });
      }
      testWidgets('$name hides it when nothing runs', (tester) async {
        await _pump(tester, HomeLoaded(summary(null)));
        expect(find.text(message), findsNothing);
        expect(find.text('Resume'), findsNothing);
        expect(find.byType(AppBanner), findsNothing);
      });
      for (final width in [360.0, 1280.0]) {
        testWidgets('$name has no overflow at $width', (tester) async {
          await _pump(
            tester,
            HomeLoaded(summary('group-id')),
            width: width,
            textScale: 2,
          );
          expect(find.text(message), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
    for (final width in [360.0, 1280.0]) {
      testWidgets('comes before the hero and expiry banner at $width', (
        tester,
      ) async {
        await _pump(
          tester,
          HomeLoaded(
            _ready(
              runningMock: 'group-id',
              expiry: ExpiryWarning(9, DateTime(2026, 11, 11)),
            ),
          ),
          width: width,
        );
        final mock = tester.getTopLeft(find.text(message)).dy;
        final hero = tester.getTopLeft(find.byType(HomeHero)).dy;
        final expiry = tester
            .getTopLeft(find.textContaining('access ends in'))
            .dy;
        expect(mock, lessThan(hero));
        expect(hero, lessThan(expiry));
        expect(tester.takeException(), isNull);
      });
    }
    testWidgets('comes above the finished card', (tester) async {
      await _pump(tester, HomeLoaded(finished('group-id')));
      expect(
        tester.getTopLeft(find.text(message)).dy,
        lessThan(tester.getTopLeft(find.text('You finished SAT Math')).dy),
      );
    });
  });
}
