part of 'app_router_test.dart';

QuizRunning _leaveQuiz({
  Duration remaining = const Duration(minutes: 20),
  bool submitting = false,
  bool unsaved = false,
  AppError? saveError,
}) => QuizRunning(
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
        kind: QuizKind.mcq,
        difficulty: 'M',
        stemMd: 'Pick one.',
        choices: [QuizChoice('A', 'One'), QuizChoice('B', 'Two')],
      ),
      // Two questions: the phone footer shows Next, as a real quiz does.
      QuizQuestion(
        id: 'q2',
        kind: QuizKind.mcq,
        difficulty: 'M',
        stemMd: 'Pick again.',
        choices: [QuizChoice('A', 'One'), QuizChoice('B', 'Two')],
      ),
    ],
  ),
  remaining: remaining,
  submitting: submitting,
  unsaved: unsaved,
  saveError: saveError,
);

/// A quiz pushed over its topic, as the topic page opens it; states are pushed
/// through the returned controller.
Future<(GoRouter, StreamController<QuizState>)> _pumpGuardedQuiz(
  WidgetTester tester, {
  QuizState? initial,
  double width = 1280,
  ExitGuard? guard,
  AuthCubit? auth,
  Listenable? refresh,
}) async {
  if (guard != null) {
    getIt.registerSingleton<ExitGuard>(guard);
    addTearDown(() => getIt.unregister<ExitGuard>());
  }
  final states = StreamController<QuizState>.broadcast();
  addTearDown(states.close);
  await unregisterFakeQuizCubit();
  getIt.registerFactory<QuizCubit>(() {
    final cubit = FakeQuizCubit();
    whenListen(cubit, states.stream, initialState: initial ?? _leaveQuiz());
    when(() => cubit.start(any())).thenAnswer((_) async {});
    when(cubit.close).thenAnswer((_) async {});
    return cubit;
  });
  _viewport(tester, width);
  // The submitting bar never settles otherwise.
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final router = createRouter(
    initialLocation: AppRoutes.topic('t1'),
    auth: auth,
    refresh: refresh,
  );
  addTearDown(router.dispose);
  if (auth == null) {
    await _pumpRouter(tester, router);
  } else {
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
  }
  unawaited(
    router.push<void>(AppRoutes.quiz('t1'), extra: QuizEntry.startOrResume),
  );
  await tester.pumpAndSettle();
  expect(find.byType(QuizScreen), findsOneWidget);
  return (router, states);
}

final Finder _leaveQuestion = find.text(QuizCopy.leaveTitle);

void _quizLeaveCases() {
  final attempts = <(String, Future<void> Function(WidgetTester, GoRouter))>[
    (
      'another section',
      (tester, router) async => router.go(AppRoutes.home),
    ),
    ('a pop', (tester, router) async => router.pop()),
    (
      'system Back',
      (tester, router) async {
        await tester.binding.handlePopRoute();
      },
    ),
    (
      'the header control',
      (tester, router) async => tester.tap(find.text(QuizCopy.leaveQuiz)),
    ),
  ];
  for (final (name, attempt) in attempts) {
    testWidgets('PRC-03: leaving a running quiz by $name asks once', (
      tester,
    ) async {
      final (router, _) = await _pumpGuardedQuiz(tester);
      await attempt(tester, router);
      await tester.pumpAndSettle();
      expect(_leaveQuestion, findsOneWidget);
      expect(find.text(LearningCopy.leaveSavedBody), findsOneWidget);
      await tester.tap(find.text(LearningCopy.keepGoing));
      await tester.pumpAndSettle();
      expect(_leaveQuestion, findsNothing);
      expect(router.state.matchedLocation, AppRoutes.quiz('t1'));

      await attempt(tester, router);
      await tester.pumpAndSettle();
      expect(_leaveQuestion, findsOneWidget);
      await tester.tap(find.text(LearningCopy.leave));
      await tester.pumpAndSettle();
      expect(_leaveQuestion, findsNothing);
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        isNot(AppRoutes.quiz('t1')),
      );
    });
  }

  testWidgets(
    'PRC-03: Alt+Left on a running quiz asks before leaving',
    (tester) async {
      final (router, _) = await _pumpGuardedQuiz(tester);
      await _pressAltLeft(tester);
      await tester.pumpAndSettle();
      expect(_leaveQuestion, findsOneWidget);
      await _pressAltLeft(tester);
      await tester.pumpAndSettle();
      expect(_leaveQuestion, findsOneWidget);
      await tester.tap(find.text(LearningCopy.leave));
      await tester.pumpAndSettle();
      expect(router.state.matchedLocation, AppRoutes.topic('t1'));
      expect(_leaveQuestion, findsNothing);
    },
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('PRC-03: Enter on the open question does not leave', (
    tester,
  ) async {
    final (router, _) = await _pumpGuardedQuiz(tester);
    await tester.tap(find.text(QuizCopy.leaveQuiz));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_leaveQuestion, findsOneWidget);
    expect(router.state.matchedLocation, AppRoutes.quiz('t1'));
  });

  testWidgets('PRC-03: a second attempt does not stack another question', (
    tester,
  ) async {
    final (router, _) = await _pumpGuardedQuiz(tester);
    router.go(AppRoutes.home);
    await tester.pumpAndSettle();
    router.go(AppRoutes.skills);
    await tester.pumpAndSettle();
    expect(_leaveQuestion, findsOneWidget);
    await tester.tap(find.text(LearningCopy.keepGoing));
    await tester.pumpAndSettle();
    expect(_leaveQuestion, findsNothing);
    expect(router.state.matchedLocation, AppRoutes.quiz('t1'));
  });

  for (final width in [360.0, 1280.0]) {
    testWidgets('PRC-03: a running quiz has one leave control at $width', (
      tester,
    ) async {
      await _pumpGuardedQuiz(tester, width: width);
      expect(find.byTooltip('Back to Courses'), findsNothing);
      expect(find.text(LearningCopy.backToTopic), findsNothing);
      expect(find.byTooltip(LearningCopy.backToTopic), findsNothing);
      expect(
        width < 600
            ? find.byTooltip(QuizCopy.leaveQuiz)
            : find.text(QuizCopy.leaveQuiz),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final (name, state) in <(String, QuizState)>[
    ('submitting', _leaveQuiz(submitting: true)),
    ('time is up', _leaveQuiz(remaining: Duration.zero)),
    ('it failed to load', const QuizFailed(AppError(ErrorCodes.network))),
  ]) {
    testWidgets('PRC-03: no question when $name', (tester) async {
      final guard = ExitGuard();
      final (router, _) = await _pumpGuardedQuiz(
        tester,
        initial: state,
        guard: guard,
      );
      expect(await guard.canExit(), isTrue);
      router.go(AppRoutes.home);
      await tester.pumpAndSettle();
      expect(_leaveQuestion, findsNothing);
      expect(router.state.matchedLocation, AppRoutes.home);
    });
  }

  testWidgets('PRC-03: no question after the quiz is submitted', (
    tester,
  ) async {
    final guard = ExitGuard();
    final (router, states) = await _pumpGuardedQuiz(tester, guard: guard);
    states.add(
      const QuizSubmitted(
        QuizReport(
          attemptId: 'a1',
          scoreRaw: 1,
          scoreTotal: 1,
          scorePct: 100,
          passMark: 70,
          passed: true,
          nextTopic: null,
          retakeAt: null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_leaveQuestion, findsNothing);
    expect(router.state.matchedLocation, AppRoutes.quizResult('t1'));
    expect(await guard.canExit(), isTrue);
  });

  testWidgets('PRC-03: an open question closes itself on time-up', (
    tester,
  ) async {
    final (router, states) = await _pumpGuardedQuiz(tester);
    router.go(AppRoutes.home);
    await tester.pumpAndSettle();
    states.add(_leaveQuiz(remaining: Duration.zero, submitting: true));
    await tester.pumpAndSettle();
    expect(_leaveQuestion, findsNothing);
    expect(router.state.matchedLocation, AppRoutes.quiz('t1'));
  });

  testWidgets('PRC-03: the open question says when answers are not saved', (
    tester,
  ) async {
    final (_, states) = await _pumpGuardedQuiz(
      tester,
      initial: _leaveQuiz(unsaved: true),
    );
    await tester.tap(find.text(QuizCopy.leaveQuiz));
    await tester.pumpAndSettle();
    expect(find.text(LearningCopy.leaveUnsavedBody), findsOneWidget);
    expect(find.text(LearningCopy.leaveSavedBody), findsNothing);
    states.add(_leaveQuiz());
    await tester.pumpAndSettle();
    expect(find.text(LearningCopy.leaveSavedBody), findsOneWidget);
  });

  testWidgets('PRC-03: save stopped, Back to topic does not ask', (
    tester,
  ) async {
    final (router, _) = await _pumpGuardedQuiz(
      tester,
      initial: _leaveQuiz(
        saveError: const AppError(ErrorCodes.invalidInput),
        unsaved: true,
      ),
    );
    await tester.tap(find.text(LearningCopy.backToTopic));
    await tester.pumpAndSettle();
    expect(_leaveQuestion, findsNothing);
    expect(router.state.matchedLocation, AppRoutes.topic('t1'));
  });

  testWidgets('PRC-03: an ended session redirects without asking', (
    tester,
  ) async {
    final auth = auth_screens.MockAuthCubit();
    const signedIn = AuthSignedIn(AppUser(id: 'u1', email: 'email'));
    final sessions = StreamController<AuthState>.broadcast();
    addTearDown(sessions.close);
    whenListen(auth, sessions.stream, initialState: signedIn);
    final refresh = ValueNotifier(0);
    addTearDown(refresh.dispose);
    final (router, _) = await _pumpGuardedQuiz(
      tester,
      auth: auth,
      refresh: refresh,
    );
    when(() => auth.state).thenReturn(const AuthSignedOut());
    refresh.value++;
    await tester.pumpAndSettle();
    expect(_leaveQuestion, findsNothing);
    expect(
      router.routeInformationProvider.value.uri.path,
      AppRoutes.signIn,
    );
  });

  testWidgets('PRC-03: a window close asks once and stays or leaves', (
    tester,
  ) async {
    var restores = 0;
    final guard = ExitGuard(restore: () async => restores++);
    await _pumpGuardedQuiz(tester, guard: guard);
    final first = guard.canExit();
    await tester.pumpAndSettle();
    expect(await guard.canExit(), isFalse);
    await tester.pumpAndSettle();
    expect(_leaveQuestion, findsOneWidget);
    expect(restores, 2);
    await tester.tap(find.text(LearningCopy.keepGoing));
    await tester.pumpAndSettle();
    expect(await first, isFalse);

    final second = guard.canExit();
    await tester.pumpAndSettle();
    await tester.tap(find.text(LearningCopy.leave));
    await tester.pumpAndSettle();
    expect(await second, isTrue);
  });

  testWidgets('PRC-03: a window close during the question adds no other', (
    tester,
  ) async {
    final guard = ExitGuard();
    await _pumpGuardedQuiz(tester, guard: guard);
    await tester.tap(find.text(QuizCopy.leaveQuiz));
    await tester.pumpAndSettle();
    expect(await guard.canExit(), isFalse);
    await tester.pumpAndSettle();
    expect(_leaveQuestion, findsOneWidget);
  });

  testWidgets('PRC-03: a failed submit with time left is guarded again', (
    tester,
  ) async {
    final guard = ExitGuard();
    final (_, states) = await _pumpGuardedQuiz(tester, guard: guard);
    states.add(_leaveQuiz(submitting: true));
    await tester.pumpAndSettle();
    expect(await guard.canExit(), isTrue);
    states.add(_leaveQuiz());
    await tester.pumpAndSettle();
    final close = guard.canExit();
    await tester.pumpAndSettle();
    expect(_leaveQuestion, findsOneWidget);
    await tester.tap(find.text(LearningCopy.keepGoing));
    await tester.pumpAndSettle();
    expect(await close, isFalse);
  });

  testWidgets('PRC-03: disposing the quiz unregisters the window guard', (
    tester,
  ) async {
    final guard = ExitGuard();
    await _pumpGuardedQuiz(tester, guard: guard);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(await guard.canExit(), isTrue);
  });
}
