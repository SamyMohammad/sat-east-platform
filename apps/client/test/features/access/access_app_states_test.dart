import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/links/external_link_launcher.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/catalogue/data/models/catalogue_course_model.dart';
import 'package:sat_east_client/features/catalogue/data/models/course_page_model.dart';
import 'package:sat_east_client/features/catalogue/domain/usecases/check_course_preview.dart';
import 'package:sat_east_client/features/catalogue/domain/usecases/find_free_topic.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/free_topic_cubit.dart';
import 'package:sat_east_client/features/course_map/presentation/cubit/course_map_cubit.dart';
import 'package:sat_east_client/features/course_map/presentation/cubit/course_map_state.dart';
import 'package:sat_east_client/features/course_map/presentation/screens/course_map_screen.dart';
import 'package:sat_east_client/features/home/domain/entities/home_summary.dart';
import 'package:sat_east_client/features/home/presentation/cubit/home_cubit.dart';
import 'package:sat_east_client/features/home/presentation/cubit/home_state.dart';
import 'package:sat_east_client/features/home/presentation/screens/home_screen.dart';
import 'package:sat_east_client/features/mock/domain/entities/mock_entities.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_hub_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/screens/mock_hub_screen.dart';
import 'package:sat_east_client/features/mock/presentation/screens/mock_pre_exam_screen.dart';
import 'package:sat_east_client/features/skills/presentation/cubit/skills_cubit.dart';
import 'package:sat_east_client/features/skills/presentation/cubit/skills_state.dart';
import 'package:sat_east_client/features/skills/presentation/screens/skills_screen.dart';

import '../auth/presentation/screens/auth_screen_harness.dart' as auth;
import '../catalogue/catalogue_fixtures.dart';
import '../course_map/course_map_fixtures.dart';
import '../mock/mock_fakes.dart';

class _HomeCubit extends MockCubit<HomeState> implements HomeCubit {}

class _SkillsCubit extends MockCubit<SkillsState> implements SkillsCubit {}

const _email = 'a.rather.long.student.name@international-school.example.com';
const _contact = 'mailto:teacher@example.com';
final _selling = RegExp(
  r'price|buy|purchas|\bpay|activat|\bcode\b|enrol|EGP',
  caseSensitive: false,
);

enum _Tab { home, courses, skills, mock, preExam }

typedef _Page = ({
  Future<void> Function() resume,
  int Function() reloads,
  int Function() quietReloads,
});

void main() {
  late FakeCatalogueRepository catalogue;
  late FakePreviewMapRepository maps;
  late List<Uri> opened;
  late auth.MockAuthCubit authCubit;

  setUp(() async {
    await getIt.reset();
    catalogue = FakeCatalogueRepository();
    maps = FakePreviewMapRepository();
    opened = [];
    authCubit = auth.mockCubit(
      const AuthSignedIn(AppUser(id: 'u1', email: _email)),
    );
    getIt
      ..registerFactory<FreeTopicCubit>(
        () => FreeTopicCubit(
          FindFreeTopic(catalogue, CheckCoursePreview(maps)),
        ),
      )
      ..registerSingleton<ExternalLinkLauncher>((url) async {
        opened.add(url);
        return true;
      });
  });

  tearDown(() async {
    Env.supportContactOverride = null;
    await getIt.reset();
  });

  void offerFreeTopic() => catalogue
    ..catalogue = Success([catalogueCourseFromJson(coursePayload)])
    ..page = Success(coursePageFromJson(pagePayload));

  /// Pumps one tab in its no-course or expired state, at its real location.
  Future<_Page> pump(
    WidgetTester tester,
    _Tab tab, {
    bool expired = false,
    bool accessApp = true,
    double width = 360,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 1600);
    addTearDown(tester.view.reset);
    final code = expired ? ErrorCodes.accessExpired : ErrorCodes.notEnrolled;
    late final Widget view;
    late final String location;
    late final int Function() reloads;
    late final int Function() quietReloads;
    switch (tab) {
      case _Tab.home:
        final cubit = _HomeCubit();
        whenListen(
          cubit,
          const Stream<HomeState>.empty(),
          initialState: HomeLoaded(
            expired
                ? const HomeExpired('Student')
                : const HomeNotEnrolled('Student'),
          ),
        );
        var retries = 0;
        var refreshes = 0;
        when(cubit.retry).thenAnswer((_) async => retries++);
        when(cubit.refresh).thenAnswer((_) async => refreshes++);
        view = BlocProvider<HomeCubit>.value(
          value: cubit,
          child: HomeView(accessApp: accessApp),
        );
        location = AppRoutes.home;
        reloads = () => retries;
        quietReloads = () => refreshes;
      case _Tab.courses:
        final cubit = FakeCourseMapCubit();
        whenListen(
          cubit,
          const Stream<CourseMapState>.empty(),
          initialState: CourseMapFailed(AppError(code)),
        );
        var retries = 0;
        var refreshes = 0;
        when(cubit.retry).thenAnswer((_) async => retries++);
        when(cubit.refresh).thenAnswer((_) async => refreshes++);
        view = BlocProvider<CourseMapCubit>.value(
          value: cubit,
          child: CourseMapView(accessApp: accessApp),
        );
        location = AppRoutes.courses;
        reloads = () => retries;
        quietReloads = () => refreshes;
      case _Tab.skills:
        final cubit = _SkillsCubit();
        whenListen(
          cubit,
          const Stream<SkillsState>.empty(),
          initialState: SkillsFailed(AppError(code)),
        );
        var retries = 0;
        var refreshes = 0;
        when(cubit.retry).thenAnswer((_) async => retries++);
        when(cubit.refresh).thenAnswer((_) async => refreshes++);
        view = BlocProvider<SkillsCubit>.value(
          value: cubit,
          child: SkillsView(accessApp: accessApp),
        );
        location = AppRoutes.skills;
        reloads = () => retries;
        quietReloads = () => refreshes;
      case _Tab.mock || _Tab.preExam:
        final repo = FakeMockRepository()
          ..course = const Success(null)
          ..absence = Success(expired ? SatAbsence.ended : SatAbsence.none);
        final cubit = MockHubCubit(repo);
        addTearDown(cubit.close);
        await cubit.load();
        view = BlocProvider<MockHubCubit>.value(
          value: cubit,
          child: tab == _Tab.mock
              ? MockHubView(accessApp: accessApp)
              : MockPreExamView(accessApp: accessApp),
        );
        location = tab == _Tab.mock ? AppRoutes.mockExams : AppRoutes.mockStart;
        reloads = () => repo.courseCalls - 1;
        quietReloads = () => 0;
    }
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: location,
          builder: (_, state) => Scaffold(
            body: state.uri.queryParameters['course'] == null
                ? view
                : Text('preview:${state.uri.queryParameters['course']}'),
          ),
        ),
        if (location != AppRoutes.courses)
          GoRoute(
            path: AppRoutes.courses,
            builder: (_, state) => Scaffold(
              body: Text('preview:${state.uri.queryParameters['course']}'),
            ),
          ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider<AuthCubit>.value(
        value: authCubit,
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (
      resume: () async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
      },
      reloads: reloads,
      quietReloads: quietReloads,
    );
  }

  void expectNoSellingWording(WidgetTester tester) {
    for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
      expect(text.text.toPlainText(), isNot(contains(_selling)));
    }
  }

  test('ACC-02: the access-app copy never mentions buying or activating', () {
    for (final copy in [
      LearningCopy.accessAppNoCourses,
      LearningCopy.noCourseBody(_email),
      LearningCopy.expiredTitle,
      LearningCopy.expiredBody,
      LearningCopy.checkAgain,
      LearningCopy.signOut,
      LearningCopy.contactTeacher,
      LearningCopy.tryFreeTopic,
      LearningCopy.signInForFreeTopic,
      LearningCopy.accessAppSignInSubtitle,
      LearningCopy.accessAppSignUpNote,
    ]) {
      expect(copy, isNot(contains(_selling)));
    }
  });

  for (final (tab, width) in [
    for (final tab in _Tab.values)
      for (final width in [360.0, 1280.0]) (tab, width),
  ]) {
    testWidgets('ACC-02: ${tab.name} no course explains the next step '
        'at $width', (tester) async {
      final page = await pump(tester, tab, width: width);

      expect(find.text(LearningCopy.accessAppNoCourses), findsOneWidget);
      expect(find.text(LearningCopy.noCourseBody(_email)), findsOneWidget);
      expect(find.text('Try the free topic'), findsNothing);
      expect(find.text('Contact your teacher'), findsNothing);
      expectNoSellingWording(tester);
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();
      expect(page.reloads(), 1);
      await tester.ensureVisible(find.text('Sign out'));
      await tester.tap(find.text('Sign out'));
      verify(authCubit.signOut).called(1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ACC-02: ${tab.name} expired says progress is saved '
        'at $width', (tester) async {
      Env.supportContactOverride = _contact;
      final page = await pump(tester, tab, expired: true, width: width);

      expect(find.text('Access ended'), findsOneWidget);
      expect(
        find.text(
          'Your access has ended. Your progress is saved. '
          'Contact your teacher.',
        ),
        findsOneWidget,
      );
      expect(find.text('Sign out'), findsNothing);
      expectNoSellingWording(tester);
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();
      expect(page.reloads(), 1);
      await tester.tap(find.text('Contact your teacher'));
      await tester.pump();
      expect(opened, [Uri.parse(_contact)]);
    });
  }

  for (final (name, view) in [
    ('hub', const MockHubView(accessApp: true)),
    ('pre-exam', const MockPreExamView(accessApp: true)),
  ]) {
    testWidgets('ACC-02: mock $name for another course stays neutral', (
      tester,
    ) async {
      final repo = FakeMockRepository()
        ..course = const Success(null)
        ..absence = const Success(SatAbsence.otherCourse);
      final cubit = MockHubCubit(repo);
      addTearDown(cubit.close);
      await cubit.load();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: BlocProvider<MockHubCubit>.value(value: cubit, child: view),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(MockCopy.noCourseTitle), findsOneWidget);
      expect(find.text(MockCopy.noCourseMessage), findsNothing);
      expect(find.text(LearningCopy.accessAppNoCourses), findsNothing);
      expect(find.text(LearningCopy.noCourseBody(_email)), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('ACC-02: the no-course card offers the free topic', (
    tester,
  ) async {
    offerFreeTopic();
    await pump(tester, _Tab.home);

    await tester.tap(find.text('Try the free topic'));
    await tester.pumpAndSettle();

    expect(find.text('preview:sat-math'), findsOneWidget);
  });

  testWidgets('ACC-02: a failed free-topic lookup keeps the card', (
    tester,
  ) async {
    catalogue.catalogue = const Failure(AppError(ErrorCodes.network));
    await pump(tester, _Tab.home);

    expect(find.text('Try the free topic'), findsNothing);
    expect(find.text('Check again'), findsOneWidget);
  });

  testWidgets('ACC-02: a contact that cannot be opened is shown', (
    tester,
  ) async {
    Env.supportContactOverride = _contact;
    await getIt.unregister<ExternalLinkLauncher>();
    getIt.registerSingleton<ExternalLinkLauncher>((_) async => false);
    await pump(tester, _Tab.home);

    await tester.tap(find.text('Contact your teacher'));
    await tester.pump();

    expect(find.text('teacher@example.com'), findsOneWidget);
  });

  for (final tab in [_Tab.home, _Tab.courses, _Tab.skills]) {
    for (final expired in [false, true]) {
      testWidgets(
        'ACC-02: ${tab.name} reloads on resume (expired: $expired)',
        (tester) async {
          final page = await pump(tester, tab, expired: expired);

          await page.resume();

          expect(page.quietReloads(), 1);
          expect(page.reloads(), 0);
        },
      );
    }

    testWidgets('ACC-02: ${tab.name} web build ignores resume', (
      tester,
    ) async {
      final page = await pump(tester, tab, accessApp: false);

      await page.resume();

      expect(page.quietReloads(), 0);
    });
  }
}
