import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/window/exit_guard.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_state.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_state.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/screens/mock_exam_screen.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view.dart';

import '../../features/auth/presentation/screens/auth_screen_harness.dart'
    as auth_screens;
import '../../features/mock/mock_fakes.dart';
import '../../features/mock/presentation/mock_exam_fixture.dart'
    show fakeReportCubit;
import 'fake_mock_hub_cubit.dart';

class _FakeMockExamCubit extends MockCubit<MockExamState>
    implements MockExamCubit {}

final _module = MockExamModule(
  module: fakeModule(serverNow: DateTime.utc(2026, 12, 6, 10)),
  remaining: const Duration(minutes: 10),
);

/// Registers a fake exam cubit in [state]; returns the group ids it was
/// created with.
List<String> _registerExamCubit(MockExamState state) {
  final groupIds = <String>[];
  getIt.registerFactoryParam<MockExamCubit, String, void>((groupId, _) {
    groupIds.add(groupId);
    final cubit = _FakeMockExamCubit();
    whenListen(
      cubit,
      const Stream<MockExamState>.empty(),
      initialState: state,
    );
    when(cubit.start).thenAnswer((_) async {});
    when(cubit.submitModule).thenAnswer((_) async {});
    when(cubit.close).thenAnswer((_) async {});
    return cubit;
  });
  addTearDown(() => getIt.unregister<MockExamCubit>());
  return groupIds;
}

/// `registerFakeMockHubCubit` makes `registerMock` return early, so a run that
/// reaches a finished state with a result needs its own report cubit fake.
void _registerReportCubit() {
  getIt.registerFactoryParam<MockReportCubit, String, void>(
    (_, _) => fakeReportCubit(const MockReportLoading()),
  );
  addTearDown(() => getIt.unregister<MockReportCubit>());
}

Future<GoRouter> _pumpRun(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1280, 800);
  addTearDown(tester.view.reset);
  final auth = auth_screens.mockCubit(
    const AuthSignedIn(AppUser(id: 'u1', email: 'email')),
  );
  final refresh = ValueNotifier(0);
  addTearDown(refresh.dispose);
  final router = createRouter(
    initialLocation: AppRoutes.mockRun(fakeGroupId),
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
  return router;
}

Finder _navigation() => find.byWidgetPredicate(
  (widget) =>
      widget is NavigationBar ||
      widget is NavigationRail ||
      widget is NavigationDrawer,
);

String _path(GoRouter router) => router.routeInformationProvider.value.uri.path;

void main() {
  setUpAll(() async {
    await preloadDeferredModules();
    await preloadDeferredRoutes();
  });
  setUp(registerFakeMockHubCubit);
  tearDown(unregisterFakeMockHubCubit);

  testWidgets('MCK-01: the run route opens cold without the shell nav', (
    tester,
  ) async {
    final groupIds = _registerExamCubit(_module);
    final router = await _pumpRun(tester);
    expect(find.byType(MockExamScreen), findsOneWidget);
    expect(find.byType(QuestionView), findsOneWidget);
    expect(_navigation(), findsNothing);
    expect(groupIds, [fakeGroupId]);
    expect(_path(router), AppRoutes.mockRun(fakeGroupId));
    expect(tester.takeException(), isNull);
  });

  testWidgets('MCK-01: leaving during a module asks first', (tester) async {
    _registerExamCubit(_module);
    final router = await _pumpRun(tester);
    router.go(AppRoutes.mockExams);
    await tester.pumpAndSettle();
    expect(find.text(MockCopy.leaveTitle), findsOneWidget);
    await tester.tap(find.text(MockCopy.keepGoing));
    await tester.pumpAndSettle();
    expect(_path(router), AppRoutes.mockRun(fakeGroupId));
    expect(find.byType(MockExamScreen), findsOneWidget);
    router.go(AppRoutes.mockExams);
    await tester.pumpAndSettle();
    await tester.tap(find.text(MockCopy.leaveButton).last);
    await tester.pumpAndSettle();
    expect(_path(router), AppRoutes.mockExams);
    expect(find.byType(MockExamScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'MCK-01: Alt+Left on a mock run asks before leaving',
    (
      tester,
    ) async {
      _registerExamCubit(_module);
      final router = await _pumpRun(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(find.text(MockCopy.leaveTitle), findsOneWidget);
      await tester.tap(find.text(MockCopy.keepGoing));
      await tester.pumpAndSettle();
      expect(router.state.matchedLocation, AppRoutes.mockRun(fakeGroupId));
    },
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('MCK-01: back from the question view asks first', (
    tester,
  ) async {
    _registerExamCubit(_module);
    final router = await _pumpRun(tester);
    tester.widget<QuestionView>(find.byType(QuestionView)).onBack!();
    await tester.pumpAndSettle();
    expect(find.text(MockCopy.leaveTitle), findsOneWidget);
    await tester.tap(find.text(MockCopy.leaveButton).last);
    await tester.pumpAndSettle();
    expect(_path(router), AppRoutes.mockExams);
  });

  testWidgets('MCK-01: the exam bar Leave item asks, then leaves', (
    tester,
  ) async {
    _registerExamCubit(_module);
    final router = await _pumpRun(tester);
    await tester.tap(find.text(MockCopy.leaveButton).last);
    await tester.pumpAndSettle();
    expect(find.text(MockCopy.leaveTitle), findsOneWidget);
    await tester.tap(find.text(MockCopy.leaveButton).last);
    await tester.pumpAndSettle();
    expect(_path(router), AppRoutes.mockExams);
  });

  testWidgets('MCK-01: a window close asks during a module', (tester) async {
    final guard = ExitGuard();
    getIt.registerSingleton<ExitGuard>(guard);
    addTearDown(() => getIt.unregister<ExitGuard>());
    _registerExamCubit(_module);
    await _pumpRun(tester);
    final close = guard.canExit();
    await tester.pumpAndSettle();
    expect(find.text(LearningCopy.leaveSavedBody), findsOneWidget);
    expect(await guard.canExit(), isFalse);
    await tester.pumpAndSettle();
    expect(find.text(MockCopy.leaveTitle), findsOneWidget);
    await tester.tap(find.text(MockCopy.keepGoing));
    await tester.pumpAndSettle();
    expect(await close, isFalse);
  });

  testWidgets('MCK-01: leaving a finished run does not ask', (tester) async {
    _registerExamCubit(
      const MockExamFinished(resultId: 'r1', result: fakeResult),
    );
    _registerReportCubit();
    final router = await _pumpRun(tester);
    router.go(AppRoutes.mockExams);
    await tester.pumpAndSettle();
    expect(find.text(MockCopy.leaveTitle), findsNothing);
    expect(_path(router), AppRoutes.mockExams);
  });
}
