import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/router/placeholder_screen.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/window/exit_guard.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/user_role.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/screens/account_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/set_new_password_screen.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/catalogue_cubit.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/course_page_cubit.dart';
import 'package:sat_east_client/features/design_gallery/presentation/gallery_screen.dart';
import 'package:sat_east_client/features/mock/presentation/screens/mock_hub_screen.dart';
import 'package:sat_east_client/features/mock/presentation/screens/mock_pre_exam_screen.dart';
import 'package:sat_east_client/features/notes/presentation/cubit/notes_viewer_cubit.dart';
import 'package:sat_east_client/features/practice/presentation/screens/practice_screen.dart';
import 'package:sat_east_client/features/practice/presentation/screens/review_screen.dart';
import 'package:sat_east_client/features/quiz/domain/entities/quiz.dart';
import 'package:sat_east_client/features/quiz/presentation/cubit/quiz_cubit.dart';
import 'package:sat_east_client/features/quiz/presentation/cubit/quiz_state.dart';
import 'package:sat_east_client/features/quiz/presentation/quiz_copy.dart';
import 'package:sat_east_client/features/quiz/presentation/quiz_entry.dart';
import 'package:sat_east_client/features/quiz/presentation/quiz_result_args.dart';
import 'package:sat_east_client/features/quiz/presentation/screens/quiz_result_screen.dart';
import 'package:sat_east_client/features/quiz/presentation/screens/quiz_screen.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_cubit.dart';
import 'package:sat_east_client/features/teacher/mock/domain/usecases/find_sat_course.dart';
import 'package:sat_east_client/features/teacher/mock/presentation/cubit/mock_form_cubit.dart';
import 'package:sat_east_client/features/teacher/mock/presentation/cubit/mock_overview_cubit.dart';
import 'package:sat_east_client/features/teacher/notes/presentation/cubit/teacher_notes_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_bank_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_editor_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_import_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_regrade_cubit.dart';
import 'package:sat_east_client/features/teacher/settings/presentation/cubit/delete_student_cubit.dart';
import 'package:sat_east_client/features/teacher/settings/presentation/cubit/teacher_settings_cubit.dart';
import 'package:sat_east_client/features/topic/presentation/cubit/topic_state.dart';
import 'package:sat_east_client/features/topic/presentation/screens/topic_screen.dart';
import 'package:sat_east_client/shared/widgets/app_shell/app_shell_destination.dart';
import 'package:sat_east_client/shared/widgets/app_shell/shell_header.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view.dart';

import '../../features/auth/presentation/screens/auth_screen_harness.dart'
    as auth_screens;
import '../../features/catalogue/catalogue_fixtures.dart';
import '../../features/teacher/course_builder/builder_fixtures.dart';
import '../../features/teacher/mock/mock_fakes.dart';
import '../../features/teacher/notes/notes_fixtures.dart';
import '../../features/teacher/questions/bank_fixtures.dart';
import '../../features/teacher/questions/editor_fixtures.dart';
import '../../features/teacher/questions/import_fixtures.dart';
import '../../features/teacher/review/review_fixtures.dart';
import '../../features/teacher/settings/settings_fixtures.dart';

import 'fake_account_cubit.dart';
import 'fake_course_map_cubit.dart';
import 'fake_home_cubit.dart';
import 'fake_mock_hub_cubit.dart';
import 'fake_notes_viewer_cubit.dart';
import 'fake_practice_cubit.dart';
import 'fake_skills_cubit.dart';
import 'fake_topic_cubit.dart';

part 'fake_quiz_cubit.dart';
part 'quiz_leave_cases.dart';

/// Opens the finished practice row of the topic fixture, then presses
/// Practice more.
Future<void> _openPractice(WidgetTester tester) async {
  await tester.tap(find.text('10 questions answered'));
  await tester.pumpAndSettle();
  await tester.tap(
    find.ancestor(
      of: find.text('Practice more'),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    ),
  );
}

void main() {
  // Teacher, mock, notes and video routes are deferred (ADR-011). A deferred
  // load can't reliably complete inside the tester's fake async zone, so
  // load them once for real; the routes then find them loaded. Registration
  // stays per test: the fakes below are registered first and win.
  setUpAll(() async {
    await preloadDeferredModules();
    await preloadDeferredRoutes();
  });
  setUp(() => getIt.registerSingleton<Captcha>(const NoCaptcha()));
  tearDown(() => getIt.unregister<Captcha>());

  setUp(registerFakeHomeCubit);
  tearDown(unregisterFakeHomeCubit);
  testWidgets('F-4: pushed route updates shell chrome and pop restores it', (
    tester,
  ) async {
    _viewport(tester, 1280);
    final router = createRouter(initialLocation: AppRoutes.topic('free'));
    addTearDown(router.dispose);
    await _pumpRouter(tester, router);
    expect(find.byTooltip('Back to Courses'), findsOneWidget);
    unawaited(router.push<void>(AppRoutes.practice('free')));
    await tester.pumpAndSettle();
    expect(find.byType(ShellHeader), findsNothing);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Back to Courses'), findsOneWidget);
  });

  testWidgets(
    'PRC-03: F5 refreshes the visible topic',
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (
      tester,
    ) async {
      var loads = 0;
      await registerFakeTopicCubit(onLoad: (_) => loads++);
      final router = createRouter(initialLocation: AppRoutes.topic('t1'));
      addTearDown(router.dispose);
      await _pumpRouter(tester, router);
      await tester.sendKeyEvent(LogicalKeyboardKey.f5);
      await tester.pumpAndSettle();
      expect(loads, 2);
    },
  );

  testWidgets(
    'F-4: browser-back key leaves an open dialog in place',
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (
      tester,
    ) async {
      final router = createRouter(initialLocation: AppRoutes.topic('t1'));
      addTearDown(router.dispose);
      await _pumpRouter(tester, router);
      unawaited(
        showDialog<void>(
          context: tester.element(find.byType(TopicScreen)),
          builder: (_) => const AlertDialog(title: Text('Dialog')),
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.browserBack);
      await tester.pumpAndSettle();
      expect(find.text('Dialog'), findsOneWidget);
      expect(router.state.matchedLocation, AppRoutes.topic('t1'));
    },
  );
  testWidgets(
    'F-4: Ctrl+2 opens Courses from Home',
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (
      tester,
    ) async {
      final router = createRouter(initialLocation: AppRoutes.home);
      addTearDown(router.dispose);
      await _pumpRouter(tester, router);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(router.state.matchedLocation, AppRoutes.courses);
    },
  );

  testWidgets('PRC-03: freshly opened topic scrolls by keyboard', (
    tester,
  ) async {
    _viewport(tester, 360);
    tester.view.physicalSize = const Size(360, 480);
    final router = createRouter(initialLocation: AppRoutes.topic('t1'));
    addTearDown(router.dispose);
    await _pumpRouter(tester, router);
    final scrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(TopicScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    final position = scrollable.position;
    expect(position.maxScrollExtent, greaterThan(0));
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(position.pixels, position.maxScrollExtent);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pumpAndSettle();
    expect(position.pixels, position.minScrollExtent);
  });

  testWidgets(
    'PRC-01: F5 leaves a pushed practice session alone',
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (
      tester,
    ) async {
      var loads = 0;
      await registerFakeTopicCubit(onLoad: (_) => loads++);
      final router = createRouter(initialLocation: AppRoutes.topic('t1'));
      addTearDown(router.dispose);
      await _pumpRouter(tester, router);
      unawaited(router.push<void>(AppRoutes.practice('t1')));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.f5);
      await tester.pumpAndSettle();
      expect(find.byType(PracticeScreen), findsOneWidget);
      expect(loads, 1);
    },
  );

  testWidgets(
    'F-4: Alt+Left returns from a topic to Courses',
    (
      tester,
    ) async {
      final router = createRouter(initialLocation: AppRoutes.topic('t1'));
      addTearDown(router.dispose);
      await _pumpRouter(tester, router);
      await _pressAltLeft(tester);
      await tester.pumpAndSettle();
      expect(router.state.matchedLocation, AppRoutes.courses);
    },
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'F-4: mouse Back returns from a topic to Courses',
    (
      tester,
    ) async {
      final router = createRouter(initialLocation: AppRoutes.topic('t1'));
      addTearDown(router.dispose);
      await _pumpRouter(tester, router);
      final mouse = await tester.startGesture(
        tester.getCenter(find.byType(TopicScreen)),
        kind: PointerDeviceKind.mouse,
        buttons: kBackMouseButton,
      );
      await mouse.up();
      await tester.pumpAndSettle();
      expect(router.state.matchedLocation, AppRoutes.courses);
    },
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'F-4: Android system Back returns from a topic to Courses',
    (tester) async {
      final router = createRouter(initialLocation: AppRoutes.topic('t1'));
      addTearDown(router.dispose);
      await _pumpRouter(tester, router);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(router.state.matchedLocation, AppRoutes.courses);
    },
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'F-4: Alt+Left stays on the page while editing an answer',
    (
      tester,
    ) async {
      final router = await _pumpRunningQuiz(tester);
      final field = find.byType(EditableText);
      await tester.enterText(field, '1');
      expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
      await _pressAltLeft(tester);
      await tester.pumpAndSettle();
      expect(router.state.matchedLocation, AppRoutes.quiz('t1'));
      expect(field, findsOneWidget);
    },
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'F-4: Ctrl+1 through Ctrl+5 leave a running quiz open',
    (
      tester,
    ) async {
      final router = await _pumpRunningQuiz(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      for (final key in [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.digit5,
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
        expect(router.state.matchedLocation, AppRoutes.quiz('t1'));
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    },
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'CRS-06: preview map survives topic return and Courses reselect',
    (tester) async {
      final slugs = <String?>[];
      await registerFakeCourseMapCubit(onSlug: slugs.add);
      final router = createRouter(initialLocation: '/courses?course=sat-math');
      addTearDown(router.dispose);
      _viewport(tester, 1280);
      await _pumpRouter(tester, router);
      router.go(AppRoutes.topic('free'));
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.queryParameters['course'],
        'sat-math',
      );
      router.pop();
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/courses');
      expect(
        router.routeInformationProvider.value.uri.queryParameters['course'],
        'sat-math',
      );
      router.go(AppRoutes.topic('free'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: _navigationFinder(),
          matching: find.text('Courses'),
        ),
      );
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/courses');
      expect(
        router.routeInformationProvider.value.uri.queryParameters['course'],
        'sat-math',
      );
      expect(slugs, ['sat-math']);
    },
  );

  testWidgets(
    'CRS-06: course map route passes query slug and replaces it on navigation',
    (tester) async {
      final slugs = <String?>[];
      await registerFakeCourseMapCubit(onSlug: slugs.add);
      final router = createRouter(initialLocation: '/courses?course=sat-math');
      addTearDown(router.dispose);
      await _pumpRouter(tester, router);
      expect(slugs, ['sat-math']);
      router.go('/courses?course=est-math');
      await tester.pump();
      await tester.pump();
      expect(slugs, ['sat-math', 'est-math']);
      router.go('/courses');
      await tester.pump();
      await tester.pump();
      expect(slugs, ['sat-math', 'est-math']);
      expect(
        router.routeInformationProvider.value.uri.queryParameters['course'],
        'est-math',
      );
    },
  );

  setUp(registerReviewFakes);
  tearDown(unregisterReviewFakes);
  setUp(() {
    getIt
      ..registerFactory<TeacherNotesCubit>(
        () => TeacherNotesCubit(actions(FakeTeacherNotesRepository())),
      )
      ..registerFactory<NotesViewerCubit>(fakeNotesViewerCubit)
      ..registerFactory<CourseBuilderCubit>(
        () => CourseBuilderCubit(FakeBuilderRepository()),
      )
      ..registerFactory<TeacherSettingsCubit>(
        () => TeacherSettingsCubit(FakeTeacherSettingsRepository()),
      )
      ..registerFactory<DeleteStudentCubit>(
        () => DeleteStudentCubit(FakeTeacherSettingsRepository()),
      )
      ..registerFactory<QuestionImportCubit>(
        () => QuestionImportCubit(FakeImportRepository(), FakeFilePicker()),
      )
      ..registerFactory<QuestionBankCubit>(
        () => QuestionBankCubit(
          FakeBankRepository(),
          schedule: FakeBankScheduler().schedule,
        ),
      )
      ..registerFactory<MockOverviewCubit>(
        () => MockOverviewCubit(
          FakeTeacherMockRepository(),
          FindSatCourse(FakeBuilderRepository()),
        ),
      )
      ..registerFactoryParam<MockFormCubit, ({int setNo, int formNo}), void>(
        (key, _) => MockFormCubit(
          FakeTeacherMockRepository(),
          FakeEditorRepository(),
          FindSatCourse(FakeBuilderRepository()),
          setNo: key.setNo,
          formNo: key.formNo,
        ),
      )
      ..registerFactory<QuestionEditorCubit>(
        () => QuestionEditorCubit(FakeEditorRepository(), FakeBankRepository()),
      )
      ..registerFactory<QuestionRegradeCubit>(
        () => QuestionRegradeCubit(FakeEditorRepository()),
      );
  });
  tearDown(() => getIt.unregister<TeacherNotesCubit>());
  tearDown(() => getIt.unregister<NotesViewerCubit>());
  tearDown(() => getIt.unregister<CourseBuilderCubit>());
  tearDown(() => getIt.unregister<TeacherSettingsCubit>());
  tearDown(() => getIt.unregister<DeleteStudentCubit>());
  tearDown(() => getIt.unregister<QuestionImportCubit>());
  tearDown(() => getIt.unregister<QuestionBankCubit>());
  tearDown(() => getIt.unregister<QuestionEditorCubit>());
  tearDown(() => getIt.unregister<QuestionRegradeCubit>());
  tearDown(() => getIt.unregister<MockOverviewCubit>());
  tearDown(() => getIt.unregister<MockFormCubit>());

  testWidgets(
    'L-3: desktop Back returns from notes opened with go to topic',
    (
      tester,
    ) async {
      final router = createRouter(initialLocation: AppRoutes.courses);
      addTearDown(router.dispose);
      await _pumpRouter(tester, router);
      router.go(AppRoutes.notes('t1', 'a1'));
      await tester.pumpAndSettle();
      expect(find.text('Notes'), findsOneWidget);
      await _pressAltLeft(tester);
      await tester.pumpAndSettle();
      expect(router.state.matchedLocation, AppRoutes.topic('t1'));
    },
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  for (final signedIn in [false, true]) {
    testWidgets('L-3: notes route requires sign-in: $signedIn', (tester) async {
      final auth = auth_screens.mockCubit(
        signedIn
            ? const AuthSignedIn(AppUser(id: 'u1', email: 'email'))
            : const AuthSignedOut(),
      );
      final refresh = ValueNotifier(0);
      addTearDown(refresh.dispose);
      final router = createRouter(
        initialLocation: '/courses/topics/t1/notes/a1',
        auth: auth,
        refresh: refresh,
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
      });
      await tester.pumpWidget(
        BlocProvider<AuthCubit>.value(
          value: auth,
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        signedIn ? '/courses/topics/t1/notes/a1' : '/sign-in',
      );
      if (signedIn) expect(find.text('Notes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  for (final path in [
    '/teacher',
    '/teacher/courses/c1',
    '/teacher/courses/c1/topics/t1',
    '/teacher/courses/c1/topics/t1/notes',
    '/teacher/settings',
    '/teacher/review',
    '/teacher/mock-exams',
    '/teacher/mock-exams/1/2',
    '/teacher/mock-exams/x/0',
    '/teacher/questions/import',
    '/teacher/questions',
    '/teacher/questions/new',
    '/teacher/questions/q1',
  ]) {
    for (final role in ['teacher', 'student', 'signedOut']) {
      testWidgets('ADM-01: $role opening $path is role gated', (tester) async {
        final state = role == 'signedOut'
            ? const AuthSignedOut()
            : AuthSignedIn(
                AppUser(
                  id: 'u1',
                  email: 'email',
                  role: UserRole.fromWire(role),
                ),
              );
        final auth = auth_screens.mockCubit(state);
        final refresh = ValueNotifier(0);
        addTearDown(refresh.dispose);
        final router = createRouter(
          initialLocation: path,
          auth: auth,
          refresh: refresh,
        );
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          router.dispose();
        });
        await tester.pumpWidget(
          BlocProvider<AuthCubit>.value(
            value: auth,
            child: MaterialApp.router(
              theme: AppTheme.light(),
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          router.routeInformationProvider.value.uri.path,
          role == 'teacher'
              ? (path == '/teacher/review' ||
                        path.startsWith('/teacher/mock-exams') ||
                        path == '/teacher/settings' ||
                        path.startsWith('/teacher/questions') ||
                        path.endsWith('/notes') ||
                        path.endsWith('/topics/t1'))
                    ? path
                    : '/teacher/courses/c1'
              : role == 'student'
              ? '/'
              : '/sign-in',
        );
        if (role == 'teacher') {
          expect(
            find.text(
              path == '/teacher/review'
                  ? 'Review queue'
                  : path == '/teacher/mock-exams'
                  ? 'SAT mock exams'
                  : path == '/teacher/mock-exams/1/2'
                  ? 'Set 1 · Form 2'
                  : path == '/teacher/mock-exams/x/0'
                  ? 'This form no longer exists'
                  : path == '/teacher/questions'
                  ? 'Question bank'
                  : (path == '/teacher/questions/new' ||
                        path == '/teacher/questions/q1')
                  ? (path.endsWith('/new') ? 'New question' : 'Edit question')
                  : path == '/teacher/questions/import'
                  ? 'Choose file'
                  : path == '/teacher/settings'
                  ? 'Pass mark'
                  : 'Linear equations',
            ),
            findsOneWidget,
          );
          expect(find.text('Coming in the next step.'), findsNothing);
          expect(_navigationFinder(), findsNothing);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  for (final path in ['/teacher/questions/q1', '/teacher/questions/new']) {
    Future<GoRouter> pumpTeacherEditor(WidgetTester tester) async {
      final auth = auth_screens.mockCubit(
        const AuthSignedIn(
          AppUser(id: 'u1', email: 'email', role: UserRole.teacher),
        ),
      );
      final refresh = ValueNotifier(0);
      addTearDown(refresh.dispose);
      final router = createRouter(
        initialLocation: path,
        auth: auth,
        refresh: refresh,
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        router.dispose();
      });
      _viewport(tester, 1280);
      await tester.pumpWidget(
        BlocProvider<AuthCubit>.value(
          value: auth,
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('QB-06: leaving a dirty editor at $path asks first', (
      tester,
    ) async {
      final router = await pumpTeacherEditor(tester);
      await tester.enterText(
        find.byKey(const ValueKey('editor-stem_md')),
        'Changed',
      );
      await tester.pumpAndSettle();
      router.go(AppRoutes.teacherQuestions);
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, path);
      router.go(AppRoutes.teacherQuestions);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Discard').last);
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        AppRoutes.teacherQuestions,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('QB-06: leaving a clean editor at $path does not ask', (
      tester,
    ) async {
      final router = await pumpTeacherEditor(tester);
      router.go(AppRoutes.teacherQuestions);
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsNothing);
      expect(
        router.routeInformationProvider.value.uri.path,
        AppRoutes.teacherQuestions,
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final (role, from, expected) in <(String, String, String)>[
    ('teacher', '/sign-in', '/teacher/courses/c1'),
    ('student', '/sign-in', '/'),
    ('teacher', '/', '/'),
  ]) {
    testWidgets('ADM-01: $role signed in on $from lands on $expected', (
      tester,
    ) async {
      final auth = auth_screens.mockCubit(
        AuthSignedIn(
          AppUser(id: 'u1', email: 'email', role: UserRole.fromWire(role)),
        ),
      );
      final refresh = ValueNotifier(0);
      addTearDown(refresh.dispose);
      final router = createRouter(
        initialLocation: from,
        auth: auth,
        refresh: refresh,
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        router.dispose();
      });
      await tester.pumpWidget(
        BlocProvider<AuthCubit>.value(
          value: auth,
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, expected);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('ADM-01: /teachers is not a teacher path', (tester) async {
    final auth = auth_screens.mockCubit(
      const AuthSignedIn(AppUser(id: 'u1', email: 'email')),
    );
    final refresh = ValueNotifier(0);
    addTearDown(refresh.dispose);
    final router = createRouter(
      initialLocation: '/teachers',
      auth: auth,
      refresh: refresh,
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    );
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/teachers');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final path in ['/catalogue', '/catalogue/sat-math']) {
    for (final (state, target) in <(AuthState, String)>[
      (const AuthSignedOut(), path),
      (const AuthSignedIn(AppUser(id: 'u1', email: 'a@b.co')), path),
      (const AuthConfirmationSent('a@b.co'), '/check-inbox'),
      (const AuthDeviceGate(devices: [], changesLeft: 1), '/devices'),
      (const AuthRecovery(), '/reset-password'),
      (const AuthResetLinkSent('a@b.co'), '/check-inbox'),
      (
        const AuthSignedOut(error: AppError(ErrorCodes.linkExpired)),
        '/forgot-password',
      ),
    ]) {
      testWidgets('PAY-01: $state on $path routes to $target', (tester) async {
        final repo = FakeCatalogueRepository()
          ..page = const Failure(AppError(ErrorCodes.invalidInput));
        getIt
          ..registerFactory<CatalogueCubit>(() => CatalogueCubit(repo))
          ..registerFactory<CoursePageCubit>(() => coursePageCubit(repo));
        addTearDown(() async {
          await getIt.unregister<CatalogueCubit>();
          await getIt.unregister<CoursePageCubit>();
        });
        final auth = auth_screens.mockCubit(state);
        final refresh = ValueNotifier(0);
        addTearDown(refresh.dispose);
        final router = createRouter(
          initialLocation: path,
          auth: auth,
          refresh: refresh,
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          BlocProvider<AuthCubit>.value(
            value: auth,
            child: MaterialApp.router(
              theme: AppTheme.light(),
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(router.routeInformationProvider.value.uri.path, target);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
  testWidgets('PAY-01: catalogue-x is not public', (tester) async {
    final auth = auth_screens.mockCubit(const AuthSignedOut());
    final refresh = ValueNotifier(0);
    addTearDown(refresh.dispose);
    final router = createRouter(
      initialLocation: '/catalogue-x',
      auth: auth,
      refresh: refresh,
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider<AuthCubit>.value(
        value: auth,
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/sign-in');
    await tester.pumpWidget(const SizedBox.shrink());
  });
  setUp(registerFakeAccountCubit);
  tearDown(unregisterFakeAccountCubit);
  testWidgets('S-34: Profile route builds My account', (tester) async {
    _viewport(tester, 360);
    final router = createRouter(initialLocation: AppRoutes.profile);
    addTearDown(router.dispose);
    await _pumpRouter(tester, router);
    expect(find.byType(AccountScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final width in [360.0, 1280.0]) {
    for (final (path, type, state) in [
      (AppRoutes.forgotPassword, ForgotPasswordScreen, const AuthSignedOut()),
      (AppRoutes.resetPassword, SetNewPasswordScreen, const AuthRecovery()),
    ]) {
      testWidgets('S-03: $path builds its auth screen at $width', (
        tester,
      ) async {
        _viewport(tester, width);
        final router = createRouter(initialLocation: path);
        addTearDown(router.dispose);
        await tester.pumpWidget(
          BlocProvider<AuthCubit>.value(
            value: auth_screens.mockCubit(state),
            child: MaterialApp.router(
              theme: AppTheme.light(),
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(type), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
  final destinations = [
    (AppRoutes.home, 'Home'),
    (AppRoutes.courses, 'Courses'),
    (AppRoutes.skills, 'Skills'),
    (AppRoutes.mockExams, 'Mock exams'),
    (AppRoutes.profile, 'Profile'),
  ];

  setUp(registerFakeTopicCubit);
  tearDown(unregisterFakeTopicCubit);
  setUp(registerFakeCourseMapCubit);
  tearDown(unregisterFakeCourseMapCubit);
  setUp(registerFakePracticeCubit);
  tearDown(unregisterFakePracticeCubit);
  setUp(registerFakeQuizCubit);
  tearDown(unregisterFakeQuizCubit);
  setUp(registerFakeSkillsCubit);
  tearDown(unregisterFakeSkillsCubit);
  setUp(registerFakeMockHubCubit);
  tearDown(unregisterFakeMockHubCubit);

  const passedReport = QuizReport(
    attemptId: 'a1',
    scoreRaw: 9,
    scoreTotal: 12,
    scorePct: 75,
    passMark: 70,
    passed: true,
    nextTopic: null,
    retakeAt: null,
  );
  for (final (page, path, extra) in <(String, String, Object?)>[
    ('topic', AppRoutes.topic('x'), null),
    ('practice', AppRoutes.practice('x'), null),
    ('quiz', AppRoutes.quiz('x'), QuizEntry.startOrResume),
    ('quiz result', AppRoutes.quizResult('x'), passedReport),
  ]) {
    for (final back in ['pop', 'go', 'Courses tab']) {
      testWidgets('L-1: staging courses reloads after $page via $back', (
        tester,
      ) async {
        var loads = 0;
        await registerFakeCourseMapCubit(onLoad: () => loads++);
        _viewport(tester, 1280);
        final router = createRouter(initialLocation: AppRoutes.courses);
        addTearDown(router.dispose);
        await _pumpRouter(tester, router);
        expect(loads, 1);
        final fromTopic = page == 'quiz' && back == 'Courses tab';
        if (fromTopic) {
          router.go(AppRoutes.topic('x'));
          await tester.pumpAndSettle();
        }
        unawaited(router.push<void>(path, extra: extra));
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.last.matchedLocation,
          path,
        );
        if (page == 'quiz result') {
          expect(find.text('Quiz passed'), findsOneWidget);
        }
        expect(loads, 1);
        if (back == 'pop') {
          router.pop();
        } else if (back == 'go') {
          router.go(AppRoutes.courses);
        } else {
          if (fromTopic) {
            // The quiz has no shell header; a failed load has its own button.
            await tester.tap(find.text('Back to topic'));
            await tester.pumpAndSettle();
            expect(router.state.matchedLocation, AppRoutes.topic('x'));
          }
          await tester.tap(
            find.descendant(
              of: _navigationFinder(),
              matching: find.text('Courses'),
            ),
          );
        }
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.last.matchedLocation,
          AppRoutes.courses,
        );
        expect(loads, 2);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  testWidgets('L-1: staging courses reloads after switching shell branches', (
    tester,
  ) async {
    var loads = 0;
    await registerFakeCourseMapCubit(onLoad: () => loads++);
    _viewport(tester, 1280);
    final router = createRouter(initialLocation: AppRoutes.courses);
    addTearDown(router.dispose);
    await _pumpRouter(tester, router);
    router.go(AppRoutes.skills);
    await tester.pumpAndSettle();
    expect(loads, 1);
    await tester.tap(
      find.descendant(
        of: _navigationFinder(),
        matching: find.text('Courses'),
      ),
    );
    await tester.pumpAndSettle();
    expect(loads, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('L-1: staging reselecting visible Courses reloads the map', (
    tester,
  ) async {
    var loads = 0;
    await registerFakeCourseMapCubit(onLoad: () => loads++);
    _viewport(tester, 1280);
    final router = createRouter(initialLocation: AppRoutes.courses);
    addTearDown(router.dispose);
    await _pumpRouter(tester, router);
    expect(loads, 1);
    await tester.tap(
      find.descendant(
        of: _navigationFinder(),
        matching: find.text('Courses'),
      ),
    );
    await tester.pumpAndSettle();
    expect(loads, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('PRC-01: staging cold topic Practice button uses loaded title', (
    tester,
  ) async {
    _viewport(tester, 1280);
    final router = createRouter(initialLocation: AppRoutes.topic('t1'));
    addTearDown(router.dispose);
    await _pumpRouter(tester, router);
    await _openPractice(tester);
    await tester.pumpAndSettle();
    expect(
      tester.widget<QuestionView>(find.byType(QuestionView)).title,
      'Linear equations',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('PRC-01: staging topic Practice button preserves topic title', (
    tester,
  ) async {
    _viewport(tester, 1280);
    final router = createRouter();
    addTearDown(router.dispose);
    await _pumpRouter(tester, router);
    router.go(AppRoutes.topic('x'), extra: 'Linear equations');
    await tester.pumpAndSettle();
    await _openPractice(tester);
    await tester.pumpAndSettle();
    expect(
      tester.widget<QuestionView>(find.byType(QuestionView)).title,
      'Linear equations',
    );
    expect(find.text('Linear equations'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('F-4: staging cold courses link highlights Courses sidebar', (
    tester,
  ) async {
    _viewport(tester, 1280);
    final router = createRouter(initialLocation: AppRoutes.courses);
    addTearDown(router.dispose);
    await _pumpRouter(tester, router);
    expect(_selectedIndex(tester), 1);
    expect(
      find.descendant(of: _navigationFinder(), matching: find.text('Courses')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('PRC-03: quiz result helper preserves the topic ID', () {
    expect(AppRoutes.quizResult('x'), '/courses/topics/x/quiz/result');
  });

  for (final width in [360.0, 1280.0]) {
    testWidgets('PRC-03: cold quiz route returns to its topic at $width', (
      tester,
    ) async {
      var started = '';
      await registerFakeQuizCubit(onStart: (id) => started = id);
      _viewport(tester, width);
      final router = createRouter(initialLocation: AppRoutes.quiz('x'));
      addTearDown(router.dispose);
      await _pumpRouter(tester, router);
      expect(find.byType(QuizScreen), findsNothing);
      expect(find.byType(TopicScreen), findsOneWidget);
      expect(
        router.routeInformationProvider.value.uri.path,
        AppRoutes.topic('x'),
      );
      expect(started, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('PRC-03: explicit quiz entry starts its topic at $width', (
      tester,
    ) async {
      var started = '';
      await registerFakeQuizCubit(onStart: (id) => started = id);
      _viewport(tester, width);
      final router = createRouter(initialLocation: AppRoutes.topic('x'));
      addTearDown(router.dispose);
      await _pumpRouter(tester, router);
      unawaited(
        router.push<void>(AppRoutes.quiz('x'), extra: QuizEntry.startOrResume),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<QuizScreen>(find.byType(QuizScreen)).topicId, 'x');
      expect(_navigationFinder(), findsNothing);
      expect(started, 'x');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('PRC-03: quiz result route accepts its report at $width', (
      tester,
    ) async {
      const report = QuizReport(
        attemptId: 'a1',
        scoreRaw: 9,
        scoreTotal: 12,
        scorePct: 75,
        passMark: 70,
        passed: true,
        nextTopic: null,
        retakeAt: null,
      );
      _viewport(tester, width);
      final router = createRouter();
      addTearDown(router.dispose);
      await _pumpRouter(tester, router);
      router.go(AppRoutes.quizResult('x'), extra: report);
      await tester.pumpAndSettle();
      final screen = tester.widget<QuizResultScreen>(
        find.byType(QuizResultScreen),
      );
      expect(screen.topicId, 'x');
      expect(screen.report, same(report));
      expect(find.text('Quiz passed'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('LRN-03: quiz result route accepts report with topic title', (
    tester,
  ) async {
    const report = QuizReport(
      attemptId: 'a1',
      scoreRaw: 9,
      scoreTotal: 12,
      scorePct: 75,
      passMark: 75,
      passed: true,
      nextTopic: null,
      retakeAt: null,
    );
    _viewport(tester, 360);
    final router = createRouter();
    addTearDown(router.dispose);
    await _pumpRouter(tester, router);
    router.go(
      AppRoutes.quizResult('x'),
      extra: const QuizResultArgs(report: report, topicTitle: 'Algebra'),
    );
    await tester.pumpAndSettle();
    final screen = tester.widget<QuizResultScreen>(
      find.byType(QuizResultScreen),
    );
    expect(screen.report, same(report));
    expect(screen.topicTitle, 'Algebra');
    expect(find.text('You passed Algebra'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('PRC-03: wrong quiz extra returns to topic without starting', (
    tester,
  ) async {
    var starts = 0;
    await registerFakeQuizCubit(onStart: (_) => starts++);
    _viewport(tester, 360);
    final router = createRouter();
    addTearDown(router.dispose);
    await _pumpRouter(tester, router);
    router.go(AppRoutes.quiz('x'), extra: 'start');
    await tester.pumpAndSettle();
    expect(find.byType(TopicScreen), findsOneWidget);
    expect(find.byType(QuizScreen), findsNothing);
    expect(starts, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('PRC-03: cold result link returns to the topic', (tester) async {
    _viewport(tester, 360);
    final router = createRouter(initialLocation: AppRoutes.quizResult('x'));
    addTearDown(router.dispose);
    await _pumpRouter(tester, router);
    expect(
      router.routeInformationProvider.value.uri.path,
      AppRoutes.topic('x'),
    );
    expect(find.byType(TopicScreen), findsOneWidget);
    expect(find.byType(QuizScreen), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('PRC-03: wrong result extra returns to the topic', (
    tester,
  ) async {
    _viewport(tester, 360);
    final router = createRouter();
    addTearDown(router.dispose);
    await _pumpRouter(tester, router);
    router.go(AppRoutes.quizResult('x'), extra: 'not a report');
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      AppRoutes.topic('x'),
    );
    expect(find.byType(TopicScreen), findsOneWidget);
    expect(find.byType(QuizResultScreen), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final width in [360.0, 768.0, 1280.0]) {
    for (var index = 0; index < destinations.length; index++) {
      final (path, label) = destinations[index];
      testWidgets('F-4: direct $path link selects $label at $width', (
        tester,
      ) async {
        _viewport(tester, width);
        final router = createRouter(initialLocation: path);
        try {
          await _pumpRouter(tester, router);
          expect(router.routeInformationProvider.value.uri.path, path);
          expect(_selectedIndex(tester), index);
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          router.dispose();
        }
      });
    }

    testWidgets('F-4: navigation taps change production routes at $width', (
      tester,
    ) async {
      _viewport(tester, width);
      final router = createRouter();
      try {
        await _pumpRouter(tester, router);
        for (var index = 0; index < destinations.length; index++) {
          final (path, label) = destinations[index];
          // The bottom bar (width < 600) shows the short label.
          final shown = width < 600
              ? AppShellDestination.values[index].compactLabel
              : label;
          final target = find.descendant(
            of: _navigationFinder(),
            matching: find.text(shown),
          );
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
          expect(router.routeInformationProvider.value.uri.path, path);
          expect(_selectedIndex(tester), index);
        }
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
      }
    });
  }

  testWidgets('F-4: resize preserves the production deep link and selection', (
    tester,
  ) async {
    _viewport(tester, 360);
    final router = createRouter(initialLocation: AppRoutes.mockExams);
    try {
      await _pumpRouter(tester, router);
      for (final width in [768.0, 1280.0, 360.0]) {
        tester.view.physicalSize = Size(width, 800);
        await tester.pumpAndSettle();
        expect(
          router.routeInformationProvider.value.uri.path,
          AppRoutes.mockExams,
        );
        expect(_selectedIndex(tester), 3);
        expect(tester.takeException(), isNull);
      }
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  testWidgets('MCK-01: /mock-exams shows the mock hub, not a placeholder', (
    tester,
  ) async {
    _viewport(tester, 1280);
    final router = createRouter(initialLocation: AppRoutes.mockExams);
    try {
      await _pumpRouter(tester, router);
      expect(find.byType(MockHubScreen), findsOneWidget);
      expect(find.byType(PlaceholderScreen), findsNothing);
      expect(_selectedIndex(tester), 3);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  testWidgets('MCK-01: the pre-exam page opens cold inside the shell', (
    tester,
  ) async {
    _viewport(tester, 1280);
    final router = createRouter(initialLocation: AppRoutes.mockStart);
    try {
      await _pumpRouter(tester, router);
      expect(find.byType(MockPreExamScreen), findsOneWidget);
      expect(_selectedIndex(tester), 3);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/mock-exams/start',
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  test('MCK-01: the run route encodes the group id', () {
    expect(AppRoutes.mockRun('a b'), '/mock-exams/run/a%20b');
  });

  testWidgets('PRC-01: /courses/topics/x/practice opens practice cold', (
    tester,
  ) async {
    _viewport(tester, 1280);
    final router = createRouter(initialLocation: AppRoutes.practice('x'));
    try {
      await _pumpRouter(tester, router);
      final screen = tester.widget<PracticeScreen>(find.byType(PracticeScreen));
      expect(screen.topicId, 'x');
      expect(screen.title, isNull);
      expect(
        tester.widget<QuestionView>(find.byType(QuestionView)).title,
        'Practice',
      );
      expect(find.text('Solve the equation.'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  test('LRN-04: review route is a sibling of the practice route', () {
    expect(AppRoutes.review('x'), '/courses/topics/x/review');
  });

  testWidgets('LRN-04: /courses/topics/x/review opens the review cold', (
    tester,
  ) async {
    _viewport(tester, 1280);
    final router = createRouter(initialLocation: AppRoutes.review('x'));
    try {
      await _pumpRouter(tester, router);
      final screen = tester.widget<ReviewScreen>(find.byType(ReviewScreen));
      expect(screen.topicId, 'x');
      expect(screen.title, isNull);
      expect(
        tester.widget<QuestionView>(find.byType(QuestionView)).title,
        'Review',
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  testWidgets('LRN-04: review title comes from a string extra only', (
    tester,
  ) async {
    _viewport(tester, 1280);
    final router = createRouter();
    try {
      await _pumpRouter(tester, router);
      router.go(AppRoutes.review('x'), extra: 'Linear equations');
      await tester.pumpAndSettle();
      expect(
        tester.widget<ReviewScreen>(find.byType(ReviewScreen)).title,
        'Linear equations',
      );
      router.go(AppRoutes.review('y'), extra: 42);
      await tester.pumpAndSettle();
      expect(
        tester.widget<ReviewScreen>(find.byType(ReviewScreen)).title,
        isNull,
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  testWidgets(
    'PRC-01: non-string topic extra uses the practice screen default',
    (
      tester,
    ) async {
      _viewport(tester, 1280);
      final router = createRouter();
      try {
        await _pumpRouter(tester, router);
        router.go(AppRoutes.practice('x'), extra: 42);
        await tester.pumpAndSettle();
        expect(
          tester.widget<PracticeScreen>(find.byType(PracticeScreen)).title,
          isNull,
        );
        expect(
          tester.widget<QuestionView>(find.byType(QuestionView)).title,
          'Practice',
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
      }
    },
  );

  for (final (width, scale) in [
    (360.0, 1.0),
    (1280.0, 1.0),
    (360.0, 2.0),
    (1280.0, 2.0),
  ]) {
    testWidgets('PRC-01: practice route fits $width at ${scale}x text scale', (
      tester,
    ) async {
      _viewport(tester, width);
      final router = createRouter(initialLocation: AppRoutes.practice('x'));
      try {
        await tester.pumpWidget(
          MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
              ),
              child: child!,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(PracticeScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
      }
    });
  }

  testWidgets('PRC-03: locked topic cold link shows access copy', (
    tester,
  ) async {
    await registerFakeTopicCubit(
      state: const TopicFailed(AppError(ErrorCodes.topicLocked)),
    );
    _viewport(tester, 360);
    final router = createRouter(initialLocation: AppRoutes.topic('locked'));
    try {
      await _pumpRouter(tester, router);
      expect(
        find.text('This topic is locked. Pass the previous quiz first.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  testWidgets('PRC-03: navigating to a topic passes its title extra', (
    tester,
  ) async {
    _viewport(tester, 1280);
    final router = createRouter();
    try {
      await _pumpRouter(tester, router);
      router.go(AppRoutes.topic('x'), extra: 'Systems');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.widget<TopicScreen>(find.byType(TopicScreen)).title,
        'Systems',
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  test(
    'PRC-03: route helpers preserve topic, practice and future quiz paths',
    () {
      expect(AppRoutes.topic('x'), '/courses/topics/x');
      expect(AppRoutes.practice('x'), '/courses/topics/x/practice');
      expect(AppRoutes.quiz('x'), '/courses/topics/x/quiz');
    },
  );

  testWidgets(
    'PRC-03: cold topic route opens TopicScreen without title extra',
    (tester) async {
      _viewport(tester, 360);
      final router = createRouter(initialLocation: AppRoutes.topic('x'));
      addTearDown(router.dispose);
      await _pumpRouter(tester, router);
      final screen = tester.widget<TopicScreen>(find.byType(TopicScreen));
      expect(screen.topicId, 'x');
      expect(screen.title, isNull);
      expect(find.byType(PracticeScreen), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('PRC-03: non-string topic extra is ignored', (tester) async {
    _viewport(tester, 360);
    final router = createRouter();
    addTearDown(router.dispose);
    await _pumpRouter(tester, router);
    router.go(AppRoutes.topic('x'), extra: 42);
    await tester.pumpAndSettle();
    expect(tester.widget<TopicScreen>(find.byType(TopicScreen)).title, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final back in ['pop', 'go']) {
    testWidgets('PRC-03: topic reloads when practice returns via $back', (
      tester,
    ) async {
      var loads = 0;
      await registerFakeTopicCubit(onLoad: (_) => loads++);
      _viewport(tester, 1280);
      final router = createRouter(initialLocation: AppRoutes.topic('t1'));
      addTearDown(router.dispose);
      await _pumpRouter(tester, router);
      expect(loads, 1);
      await _openPractice(tester);
      await tester.pumpAndSettle();
      expect(find.byType(PracticeScreen), findsOneWidget);
      if (back == 'pop') {
        router.pop();
      } else {
        router.go(AppRoutes.topic('t1'));
      }
      await tester.pumpAndSettle();
      expect(find.byType(TopicScreen), findsOneWidget);
      expect(loads, 2);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('F-4: /gallery is routed by default in the dev flavor', (
    tester,
  ) async {
    _viewport(tester, 1280);
    final router = createRouter(initialLocation: AppRoutes.gallery);
    try {
      await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(GalleryScreen), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  testWidgets('F-4: /gallery is not routed when includeGallery is false', (
    tester,
  ) async {
    _viewport(tester, 1280);
    final router = createRouter(
      initialLocation: AppRoutes.gallery,
      includeGallery: false,
    );
    try {
      await _pumpRouter(tester, router);
      expect(find.byType(GalleryScreen), findsNothing);
      // go_router shows its error page; no exception may escape.
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  testWidgets('F-4: /gallery shows the gallery when includeGallery is true', (
    tester,
  ) async {
    _viewport(tester, 1280);
    final router = createRouter(
      initialLocation: AppRoutes.gallery,
      includeGallery: true,
    );
    try {
      await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(GalleryScreen), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  test('P1-2: createRouter asserts that refresh requires auth', () {
    expect(
      () => createRouter(refresh: ValueNotifier<int>(0)),
      throwsAssertionError,
    );
  });
  group('leaving a quiz', _quizLeaveCases);
}

void _viewport(WidgetTester tester, double width) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 800);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<void> _pumpRouter(WidgetTester tester, GoRouter router) async {
  await tester.pumpWidget(
    BlocProvider<AuthCubit>.value(
      value: auth_screens.mockCubit(
        const AuthSignedIn(AppUser(id: 'u1', email: 'email')),
      ),
      child: MaterialApp.router(
        theme: AppTheme.light(),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _navigationFinder() => find.byWidgetPredicate(
  (widget) =>
      widget is NavigationBar ||
      widget is NavigationRail ||
      widget is NavigationDrawer,
);

int? _selectedIndex(WidgetTester tester) =>
    switch (tester.widget<Widget>(_navigationFinder())) {
      NavigationBar(:final selectedIndex) => selectedIndex,
      NavigationRail(:final selectedIndex) => selectedIndex,
      NavigationDrawer(:final selectedIndex) => selectedIndex,
      _ => throw StateError('Expected native navigation'),
    };

Future<void> _pressAltLeft(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
}

Future<GoRouter> _pumpRunningQuiz(WidgetTester tester) async {
  await registerFakeQuizCubit(
    state: QuizRunning(
      session: QuizSession(
        attemptId: 'a1',
        title: 'Quiz',
        timeLimit: const Duration(minutes: 20),
        deadline: DateTime.utc(2026, 12, 27, 12, 20),
        serverNow: DateTime.utc(2026, 12, 27, 12),
        warnAt: const Duration(seconds: 90),
        clientSeq: 0,
        answers: const {},
        questions: const [
          QuizQuestion(
            id: 'q1',
            kind: QuizKind.spr,
            difficulty: 'M',
            stemMd: 'Enter an integer.',
            choices: [],
          ),
        ],
      ),
      remaining: const Duration(minutes: 20),
    ),
  );
  _viewport(tester, 1280);
  final router = createRouter(initialLocation: AppRoutes.topic('t1'));
  addTearDown(router.dispose);
  await _pumpRouter(tester, router);
  unawaited(
    router.push<void>(
      AppRoutes.quiz('t1'),
      extra: QuizEntry.startOrResume,
    ),
  );
  await tester.pumpAndSettle();
  expect(find.byType(QuizScreen), findsOneWidget);
  return router;
}
