import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/licenses/open_source_licences_page.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/core/router/auth_refresh.dart';
import 'package:sat_east_client/core/router/deferred_route.dart';
import 'package:sat_east_client/core/router/mock_routes.dart'
    deferred as mock_routes;
import 'package:sat_east_client/core/router/return_path.dart';
import 'package:sat_east_client/core/router/shell_chrome.dart';
import 'package:sat_east_client/core/router/student_page.dart';
import 'package:sat_east_client/core/router/student_shortcuts.dart';
import 'package:sat_east_client/core/router/teacher_routes.dart'
    deferred as teacher_routes;
import 'package:sat_east_client/core/router/transitions.dart';
import 'package:sat_east_client/features/activation/presentation/screens/activate_screen.dart';
import 'package:sat_east_client/features/attempt_review/presentation/screens/attempt_review_screen.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/screens/account_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/check_inbox_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/device_gate_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/offline_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/set_new_password_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/sign_in_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/sign_up_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/web_only_screen.dart';
import 'package:sat_east_client/features/catalogue/presentation/screens/catalogue_screen.dart';
import 'package:sat_east_client/features/catalogue/presentation/screens/course_page_screen.dart';
import 'package:sat_east_client/features/course_map/presentation/screens/course_map_screen.dart';
import 'package:sat_east_client/features/design_gallery/presentation/gallery_screen.dart';
import 'package:sat_east_client/features/home/presentation/screens/home_screen.dart';
import 'package:sat_east_client/features/homework/presentation/screens/homework_screen.dart';
import 'package:sat_east_client/features/notes/presentation/screens/notes_viewer_screen.dart'
    deferred as notes_viewer;
import 'package:sat_east_client/features/payments/presentation/screens/checkout_screen.dart';
import 'package:sat_east_client/features/payments/presentation/screens/orders_screen.dart';
import 'package:sat_east_client/features/practice/presentation/screens/practice_screen.dart';
import 'package:sat_east_client/features/practice/presentation/screens/review_screen.dart';
import 'package:sat_east_client/features/quiz/domain/entities/quiz.dart';
import 'package:sat_east_client/features/quiz/presentation/quiz_entry.dart';
import 'package:sat_east_client/features/quiz/presentation/quiz_result_args.dart';
import 'package:sat_east_client/features/quiz/presentation/screens/quiz_result_screen.dart';
import 'package:sat_east_client/features/quiz/presentation/screens/quiz_screen.dart';
import 'package:sat_east_client/features/skills/presentation/screens/skills_screen.dart';
import 'package:sat_east_client/features/topic/presentation/screens/topic_screen.dart';
import 'package:sat_east_client/features/video/presentation/screens/video_player_screen.dart'
    deferred as video_player;
import 'package:sat_east_client/features/video/presentation/video_copy.dart';
import 'package:sat_east_client/shared/widgets/app_shell/app_shell.dart';
import 'package:sat_east_client/shared/widgets/app_shell/app_shell_destination.dart';
import 'package:sat_east_client/shared/widgets/app_shell/shell_back_fallback.dart';
import 'package:sat_east_client/shared/widgets/app_shell/shell_branch_stack.dart';
import 'package:sat_east_client/shared/widgets/app_splash.dart';

abstract final class AppRoutes {
  static const catalogue = '/catalogue';
  static String coursePage(String slug) =>
      '$catalogue/${Uri.encodeComponent(slug)}';
  static String coursePurchase(String slug) => '${coursePage(slug)}/buy';
  static const orders = '/orders';
  static const home = '/';
  static const activate = '/activate';
  static const courses = '/courses';
  static String topic(String id) => '/courses/topics/$id';
  static String video(String topicId, String assetId) =>
      '/courses/topics/$topicId/video/$assetId';
  static String notes(String topicId, String assetId) =>
      '/courses/topics/$topicId/notes/$assetId';
  static String practice(String id) => '/courses/topics/$id/practice';
  static String review(String id) => '/courses/topics/$id/review';
  static String homework(String id) => '/courses/topics/$id/homework';
  static String attemptReview(String id) => '/courses/attempts/$id/review';
  static String quiz(String id) => '/courses/topics/$id/quiz';
  static String quizResult(String id) => '/courses/topics/$id/quiz/result';
  static const skills = '/skills';
  static const mockExams = '/mock-exams';
  static const mockStart = '/mock-exams/start';
  static String mockRun(String groupId) =>
      '/mock-exams/run/${Uri.encodeComponent(groupId)}';
  static const profile = '/profile';
  static const licenses = '$profile/licenses';
  static const gallery = '/gallery';
  static const signIn = '/sign-in';
  static const signUp = '/sign-up';
  static const checkInbox = '/check-inbox';
  static const devices = '/devices';
  static const forgotPassword = '/forgot-password';
  static const teacher = '/teacher';
  static const teacherQuestions = '/teacher/questions';
  static const teacherQuestionImport = '/teacher/questions/import';
  static String teacherTopic(String courseId, String topicId) =>
      '/teacher/courses/$courseId/topics/$topicId';
  static String teacherVideos(String courseId, String topicId) =>
      '/teacher/courses/$courseId/topics/$topicId/videos';
  static String teacherNotes(String courseId, String topicId) =>
      '/teacher/courses/$courseId/topics/$topicId/notes';
  static const teacherSettings = '/teacher/settings';
  static const teacherReview = '/teacher/review';
  static const teacherMockExams = '/teacher/mock-exams';
  static const teacherSales = '/teacher/sales';
  static const teacherSalesRequests = '/teacher/sales/requests';
  static String teacherSalesRequest(String orderId) =>
      '$teacherSalesRequests/$orderId';
  static const teacherSalesCoupons = '/teacher/sales/coupons';
  static const teacherSalesCodes = '/teacher/sales/codes';
  static String teacherSalesCodeBatch(String batchId) =>
      '$teacherSalesCodes/$batchId';
  static const teacherSalesPrices = '/teacher/sales/prices';
  static const teacherSalesAssistants = '/teacher/sales/assistants';
  static String teacherMockForm(int setNo, int formNo) =>
      '$teacherMockExams/$setNo/$formNo';
  static const resetPassword = '/reset-password';
  static const webOnly = '/web-only';
  static const offline = '/offline';
}

/// [refresh] is owned (and disposed) by the caller; when omitted with [auth],
/// a stream-backed one is created and never disposed (tests only).
/// Auth screens read the [AuthCubit] from a `BlocProvider` above the app.
/// With [auth] set, the router redirects by session state; without it (tests)
/// there is no guard. [accessApp] (default [Env.isAccessApp]) builds the
/// store-compliant app: no activation, purchase or teacher routes, and staff
/// are sent to [AppRoutes.webOnly]. [reporter] receives failed deferred
/// loads (ADR-011). [windowsApp] (default [Env.isWindowsApp]) adds the
/// licences page.
GoRouter createRouter({
  String? initialLocation,
  bool? includeGallery,
  bool? includePurchase,
  bool? accessApp,
  bool? windowsApp,
  AuthCubit? auth,
  ErrorReporter reporter = const NoopErrorReporter(),
  Listenable? refresh,
}) {
  assert(refresh == null || auth != null, 'refresh requires auth');
  final galleryEnabled = !Env.isProd && (includeGallery ?? true);
  final isAccessApp = accessApp ?? Env.isAccessApp;
  final purchaseEnabled =
      !isAccessApp && (includePurchase ?? Env.enablePurchase);
  final licensesEnabled = windowsApp ?? Env.isWindowsApp;
  // The teacher area and the mock hub are deferred (ADR-011): their code
  // and DI load on first visit. One loader per router shares that load.
  final teacher = DeferredLoader(
    () async {
      await ensureTeacher();
      await teacher_routes.loadLibrary();
    },
    reporter: reporter,
    hint: 'deferred teacher load',
  );
  final mock = DeferredLoader(
    () async {
      await ensureMock();
      await mock_routes.loadLibrary();
    },
    reporter: reporter,
    hint: 'deferred mock load',
  );
  // Callers pass closures, not tear-offs: tearing off a deferred function
  // throws before its library has loaded.
  Widget teacherRoute(Widget Function() build) =>
      DeferredRoute(loader: teacher, builder: (_) => build());
  Widget mockRoute(Widget Function() build) =>
      DeferredRoute(loader: mock, builder: (_) => build());
  // Set by the open question editor; null until its code has loaded.
  Future<bool> Function()? confirmNewEditorLeave;
  Future<bool> Function()? confirmEditorLeave;
  Future<bool> confirmEditorExit(Future<bool> Function()? confirmLeave) async {
    if (auth != null) {
      final session = auth.state;
      if (session is! AuthSignedIn || !session.user.isTeacher) return true;
    }
    return await confirmLeave?.call() ?? true;
  }

  // Set by the open mock exam screen; null until its code has loaded.
  Future<bool> Function()? confirmMockLeave;
  Future<bool> confirmMockExit() async {
    if (auth != null && auth.state is! AuthSignedIn) return true;
    return await confirmMockLeave?.call() ?? true;
  }

  // Set by the open quiz screen.
  Future<bool> Function()? confirmQuizLeave;
  Future<bool> confirmQuizExit() async {
    if (auth != null && auth.state is! AuthSignedIn) return true;
    return await confirmQuizLeave?.call() ?? true;
  }

  // Set by the newest video page. A route is asked to leave before the page
  // that replaces it is built, so this is always the leaving one's.
  Future<void> Function()? prepareVideoExit;

  final rootOverlays = RouteOverlayObserver();
  final branchOverlays = [
    for (final _ in AppShellDestination.values) RouteOverlayObserver(),
  ];
  late final GoRouter router;

  Widget studentPage(GoRouterState state, Widget child) => StudentPage(
    key: ValueKey(state.matchedLocation),
    router: router,
    pageKey: state.pageKey,
    usesSdkScrollViews: state.matchedLocation == AppRoutes.licenses,
    blocked: () => rootOverlays.blocked,
    child: child,
  );

  Page<void> studentAxisPage(
    BuildContext context,
    GoRouterState state, {
    required Widget child,
  }) => sharedAxisPage(
    context,
    key: state.pageKey,
    child: studentPage(state, child),
  );

  // The redirect closure reads the router itself, so it cannot be inlined.
  // ignore: join_return_with_assignment
  router = GoRouter(
    initialLocation: initialLocation,
    observers: [rootOverlays],
    refreshListenable:
        refresh ?? (auth == null ? null : GoRouterRefreshStream(auth.stream)),
    redirect: (context, state) {
      final authLocation = auth == null
          ? null
          : authRedirect(
              auth.state,
              state.uri.path,
              from: state.uri.queryParameters['from'],
              galleryEnabled: galleryEnabled,
              purchaseEnabled: purchaseEnabled,
              accessApp: isAccessApp,
            );
      if (authLocation != null) return authLocation;
      return _preserveCourseQuery(
        router.routerDelegate.currentConfiguration.uri,
        state.uri,
      );
    },
    routes: [
      GoRoute(
        path: AppRoutes.catalogue,
        pageBuilder: (context, state) => fadeThroughPage(
          context,
          key: state.pageKey,
          child: const CatalogueScreen(),
        ),
      ),
      GoRoute(
        path: '${AppRoutes.catalogue}/:slug',
        pageBuilder: (context, state) => sharedAxisPage(
          context,
          key: state.pageKey,
          child: CoursePageScreen(slug: state.pathParameters['slug']!),
        ),
      ),
      // The teacher area is website-only in the access app.
      if (!isAccessApp) ...[
        GoRoute(
          path: AppRoutes.teacher,
          pageBuilder: (context, state) => fadeThroughPage(
            context,
            key: state.pageKey,
            child: teacherRoute(() => teacher_routes.courseBuilder()),
          ),
        ),
        GoRoute(
          path: '${AppRoutes.teacher}/courses/:courseId',
          pageBuilder: (context, state) => sharedAxisPage(
            context,
            key: state.pageKey,
            child: teacherRoute(
              () => teacher_routes.courseBuilder(
                courseId: state.pathParameters['courseId'],
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.teacherReview,
          pageBuilder: (context, state) => fadeThroughPage(
            context,
            key: state.pageKey,
            child: teacherRoute(() => teacher_routes.reviewQueue()),
          ),
        ),
        GoRoute(
          path: AppRoutes.teacherMockExams,
          pageBuilder: (context, state) => fadeThroughPage(
            context,
            key: state.pageKey,
            child: teacherRoute(() => teacher_routes.mockOverview()),
          ),
        ),
        GoRoute(
          path: '${AppRoutes.teacherMockExams}/:setNo/:formNo',
          pageBuilder: (context, state) => sharedAxisPage(
            context,
            key: state.pageKey,
            child: teacherRoute(
              () => teacher_routes.mockForm(
                setNo: state.pathParameters['setNo']!,
                formNo: state.pathParameters['formNo']!,
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.teacherSettings,
          pageBuilder: (context, state) => fadeThroughPage(
            context,
            key: state.pageKey,
            child: teacherRoute(() => teacher_routes.teacherSettings()),
          ),
        ),
        GoRoute(
          path: AppRoutes.teacherQuestionImport,
          pageBuilder: (context, state) => sharedAxisPage(
            context,
            key: state.pageKey,
            child: teacherRoute(() => teacher_routes.questionImport()),
          ),
        ),
        GoRoute(
          path: AppRoutes.teacherQuestions,
          pageBuilder: (context, state) => fadeThroughPage(
            context,
            key: state.pageKey,
            child: teacherRoute(() => teacher_routes.questionBank()),
          ),
        ),
        GoRoute(
          path: '${AppRoutes.teacherQuestions}/new',
          pageBuilder: (context, state) => sharedAxisPage(
            context,
            key: state.pageKey,
            child: teacherRoute(
              () => teacher_routes.questionEditor(
                onConfirmLeave: (confirm) => confirmNewEditorLeave = confirm,
              ),
            ),
          ),
          onExit: (context, state) => confirmEditorExit(confirmNewEditorLeave),
        ),
        GoRoute(
          path: '${AppRoutes.teacherQuestions}/:id',
          pageBuilder: (context, state) => sharedAxisPage(
            context,
            key: state.pageKey,
            child: teacherRoute(
              () => teacher_routes.questionEditor(
                questionId: state.pathParameters['id'],
                onConfirmLeave: (confirm) => confirmEditorLeave = confirm,
              ),
            ),
          ),
          onExit: (context, state) => confirmEditorExit(confirmEditorLeave),
        ),
        GoRoute(
          path: '${AppRoutes.teacher}/courses/:courseId/topics/:topicId',
          pageBuilder: (context, state) => sharedAxisPage(
            context,
            key: state.pageKey,
            child: teacherRoute(
              () => teacher_routes.teacherTopic(
                courseId: state.pathParameters['courseId']!,
                topicId: state.pathParameters['topicId']!,
              ),
            ),
          ),
        ),
        GoRoute(
          path: '${AppRoutes.teacher}/courses/:courseId/topics/:topicId/notes',
          pageBuilder: (context, state) => sharedAxisPage(
            context,
            key: state.pageKey,
            child: teacherRoute(
              () => teacher_routes.teacherNotes(
                courseId: state.pathParameters['courseId']!,
                topicId: state.pathParameters['topicId']!,
              ),
            ),
          ),
        ),
        GoRoute(
          path: '${AppRoutes.teacher}/courses/:courseId/topics/:topicId/videos',
          pageBuilder: (context, state) => sharedAxisPage(
            context,
            key: state.pageKey,
            child: teacherRoute(
              () => teacher_routes.teacherVideos(
                courseId: state.pathParameters['courseId']!,
                topicId: state.pathParameters['topicId']!,
              ),
            ),
          ),
        ),
      ],
      // Full screen, outside the student shell: no navigation during a run.
      GoRoute(
        path: '${AppRoutes.mockExams}/run/:groupId',
        pageBuilder: (context, state) => sharedAxisPage(
          context,
          key: state.pageKey,
          child: StudentShortcuts(
            router: router,
            blocked: () => rootOverlays.blocked,
            child: mockRoute(
              () => mock_routes.mockRun(
                groupId: state.pathParameters['groupId']!,
                onConfirmLeave: (confirm) => confirmMockLeave = confirm,
              ),
            ),
          ),
        ),
        onExit: (context, state) => confirmMockExit(),
      ),
      StatefulShellRoute(
        navigatorContainerBuilder: (context, shell, children) =>
            ShellBranchStack(
              currentIndex: shell.currentIndex,
              children: children,
            ),
        builder: (context, state, shell) {
          final chrome = shellChromeFor(
            visibleLeafPath(router) ?? AppRoutes.home,
          );
          bool blocked() =>
              rootOverlays.blocked ||
              branchOverlays[shell.currentIndex].blocked;
          void select(int index) => shell.goBranch(
            index,
            initialLocation:
                index == shell.currentIndex &&
                AppShellDestination.values[index] ==
                    AppShellDestination.courses,
          );
          final appShell = StudentShortcuts(
            router: router,
            blocked: blocked,
            onDestinationSelected: select,
            child: AppShell(
              chrome: chrome,
              selectedIndex: shell.currentIndex,
              onDestinationSelected: select,
              onBack: () =>
                  navigateBack(router, chrome.back, blocked: blocked()),
              child: shell,
            ),
          );
          if (auth == null) return appShell;
          // AuthBusy is only emitted at boot/sign-in/sign-up, never while on
          // shell paths; emitting it while signed in would unmount the shell
          // and reset the branch stacks.
          return BlocSelector<AuthCubit, AuthState, bool>(
            bloc: auth,
            selector: (s) =>
                s is AuthUnknown || s is AuthBusy || s is AuthOffline,
            builder: (_, busy) => busy ? const AppSplash() : appShell,
          );
        },
        branches: [
          for (final destination in AppShellDestination.values)
            StatefulShellBranch(
              observers: [branchOverlays[destination.index]],
              routes: [
                GoRoute(
                  path: _pathFor(destination),
                  pageBuilder: (context, state) => fadeThroughPage(
                    context,
                    key: state.pageKey,
                    child: studentPage(state, switch (destination) {
                      AppShellDestination.courses => CourseMapScreen(
                        slug: state.uri.queryParameters['course'],
                      ),
                      AppShellDestination.home => const HomeScreen(),
                      AppShellDestination.skills => const SkillsScreen(),
                      AppShellDestination.mockExams => mockRoute(
                        () => mock_routes.mockHub(),
                      ),
                      AppShellDestination.profile => const AccountScreen(),
                    }),
                  ),
                  routes: [
                    if (destination == AppShellDestination.mockExams)
                      GoRoute(
                        path: 'start',
                        pageBuilder: (context, state) => studentAxisPage(
                          context,
                          state,
                          child: mockRoute(() => mock_routes.mockPreExam()),
                        ),
                      ),
                    if (destination == AppShellDestination.profile &&
                        licensesEnabled)
                      GoRoute(
                        path: 'licenses',
                        pageBuilder: (context, state) => studentAxisPage(
                          context,
                          state,
                          child: const OpenSourceLicencesPage(),
                        ),
                      ),
                    if (destination == AppShellDestination.courses) ...[
                      GoRoute(
                        path: 'topics/:topicId',
                        pageBuilder: (context, state) => studentAxisPage(
                          context,
                          state,
                          child: TopicScreen(
                            topicId: state.pathParameters['topicId']!,
                            title: switch (state.extra) {
                              final String t => t,
                              _ => null,
                            },
                          ),
                        ),
                      ),
                      GoRoute(
                        path: 'topics/:topicId/video/:assetId',
                        pageBuilder: (context, state) => studentAxisPage(
                          context,
                          state,
                          child: _DeferredVideoPlayer(
                            topicId: state.pathParameters['topicId']!,
                            assetId: state.pathParameters['assetId']!,
                            onPrepareExit: (prepare) =>
                                prepareVideoExit = prepare,
                          ),
                        ),
                        onExit: (_, _) =>
                            prepareVideoExit?.call().then((_) => true) ?? true,
                      ),
                      GoRoute(
                        path: 'topics/:topicId/notes/:assetId',
                        pageBuilder: (context, state) => studentAxisPage(
                          context,
                          state,
                          child: _DeferredNotesViewer(
                            topicId: state.pathParameters['topicId']!,
                            assetId: state.pathParameters['assetId']!,
                          ),
                        ),
                      ),
                      GoRoute(
                        path: 'topics/:topicId/practice',
                        pageBuilder: (context, state) => studentAxisPage(
                          context,
                          state,
                          child: PracticeScreen(
                            topicId: state.pathParameters['topicId']!,
                            title: switch (state.extra) {
                              final String t => t,
                              _ => null,
                            },
                          ),
                        ),
                      ),
                      GoRoute(
                        path: 'topics/:topicId/review',
                        pageBuilder: (context, state) => studentAxisPage(
                          context,
                          state,
                          child: ReviewScreen(
                            topicId: state.pathParameters['topicId']!,
                            title: switch (state.extra) {
                              final String t => t,
                              _ => null,
                            },
                          ),
                        ),
                      ),
                      GoRoute(
                        path: 'topics/:topicId/homework',
                        pageBuilder: (context, state) => studentAxisPage(
                          context,
                          state,
                          child: HomeworkScreen(
                            topicId: state.pathParameters['topicId']!,
                          ),
                        ),
                      ),
                      GoRoute(
                        path: 'attempts/:attemptId/review',
                        pageBuilder: (context, state) => studentAxisPage(
                          context,
                          state,
                          child: AttemptReviewScreen(
                            attemptId: state.pathParameters['attemptId']!,
                            topicTitle: switch (state.extra) {
                              final String t => t,
                              _ => null,
                            },
                          ),
                        ),
                      ),
                      GoRoute(
                        path: 'topics/:topicId/quiz',
                        redirect: (context, state) =>
                            state.extra == QuizEntry.startOrResume
                            ? null
                            : AppRoutes.topic(state.pathParameters['topicId']!),
                        pageBuilder: (context, state) => studentAxisPage(
                          context,
                          state,
                          child: QuizScreen(
                            topicId: state.pathParameters['topicId']!,
                            onConfirmLeave: (confirm) =>
                                confirmQuizLeave = confirm,
                          ),
                        ),
                        onExit: (context, state) => confirmQuizExit(),
                      ),
                      GoRoute(
                        path: 'topics/:topicId/quiz/result',
                        redirect: (context, state) =>
                            state.extra is QuizReport ||
                                state.extra is QuizResultArgs
                            ? null
                            : AppRoutes.topic(state.pathParameters['topicId']!),
                        pageBuilder: (context, state) {
                          // The redirect above requires a report.
                          final args = switch (state.extra) {
                            final QuizResultArgs args => args,
                            final report => QuizResultArgs(
                              report: report! as QuizReport,
                            ),
                          };
                          return studentAxisPage(
                            context,
                            state,
                            child: QuizResultScreen(
                              topicId: state.pathParameters['topicId']!,
                              report: args.report,
                              topicTitle: args.topicTitle,
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ],
            ),
        ],
      ),
      if (!isAccessApp)
        GoRoute(
          path: AppRoutes.activate,
          pageBuilder: (context, state) => fadeThroughPage(
            context,
            key: state.pageKey,
            child: const ActivateScreen(),
          ),
        ),
      if (isAccessApp)
        GoRoute(
          path: AppRoutes.webOnly,
          pageBuilder: (context, state) => fadeThroughPage(
            context,
            key: state.pageKey,
            child: const WebOnlyScreen(),
          ),
        ),
      GoRoute(
        path: AppRoutes.offline,
        pageBuilder: (context, state) => fadeThroughPage(
          context,
          key: state.pageKey,
          child: const OfflineScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.signIn,
        pageBuilder: (context, state) => fadeThroughPage(
          context,
          key: state.pageKey,
          child: SignInScreen(
            returnTo: safeReturnPath(state.uri.queryParameters['from']),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.signUp,
        pageBuilder: (context, state) => fadeThroughPage(
          context,
          key: state.pageKey,
          child: SignUpScreen(
            returnTo: safeReturnPath(state.uri.queryParameters['from']),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        pageBuilder: (context, state) => fadeThroughPage(
          context,
          key: state.pageKey,
          child: const ForgotPasswordScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        pageBuilder: (context, state) => fadeThroughPage(
          context,
          key: state.pageKey,
          child: const SetNewPasswordScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.checkInbox,
        pageBuilder: (context, state) => fadeThroughPage(
          context,
          key: state.pageKey,
          child: const CheckInboxScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.devices,
        pageBuilder: (context, state) => fadeThroughPage(
          context,
          key: state.pageKey,
          child: const DeviceGateScreen(),
        ),
      ),
      // Purchase UI is web-only and flag-gated (ADR-006). Both routes need
      // a session; see `_isPublic` and the default sign-in redirect.
      if (purchaseEnabled) ...[
        GoRoute(
          path: '${AppRoutes.catalogue}/:slug/buy',
          pageBuilder: (context, state) => sharedAxisPage(
            context,
            key: state.pageKey,
            child: CheckoutScreen(slug: state.pathParameters['slug']!),
          ),
        ),
        GoRoute(
          path: AppRoutes.orders,
          pageBuilder: (context, state) => fadeThroughPage(
            context,
            key: state.pageKey,
            child: const OrdersScreen(),
          ),
        ),
      ],
      // The Sales area is flag-gated like the purchase UI (ADR-006, S3-7).
      // Tabs are separate routes; the bare path lands on Requests.
      if (purchaseEnabled) ...[
        GoRoute(
          path: AppRoutes.teacherSales,
          redirect: (_, _) => AppRoutes.teacherSalesRequests,
        ),
        for (final path in [
          AppRoutes.teacherSalesRequests,
          '${AppRoutes.teacherSalesRequests}/:orderId',
        ])
          GoRoute(
            path: path,
            pageBuilder: (context, state) => fadeThroughPage(
              context,
              key: state.pageKey,
              child: teacherRoute(
                () => teacher_routes.salesRequests(
                  assistant: switch (auth?.state) {
                    AuthSignedIn(:final user) => user.isAssistant,
                    _ => false,
                  },
                  query: state.uri.queryParameters,
                  orderId: state.pathParameters['orderId'],
                ),
              ),
            ),
          ),
        GoRoute(
          path: AppRoutes.teacherSalesCoupons,
          pageBuilder: (context, state) => fadeThroughPage(
            context,
            key: state.pageKey,
            child: teacherRoute(() => teacher_routes.salesCoupons()),
          ),
        ),
        for (final path in [
          AppRoutes.teacherSalesCodes,
          '${AppRoutes.teacherSalesCodes}/:batchId',
        ])
          GoRoute(
            path: path,
            pageBuilder: (context, state) => fadeThroughPage(
              context,
              key: state.pageKey,
              child: teacherRoute(
                () => teacher_routes.salesCodes(
                  batchId: state.pathParameters['batchId'],
                ),
              ),
            ),
          ),
        GoRoute(
          path: AppRoutes.teacherSalesPrices,
          pageBuilder: (context, state) => fadeThroughPage(
            context,
            key: state.pageKey,
            child: teacherRoute(() => teacher_routes.salesPrices()),
          ),
        ),
        GoRoute(
          path: AppRoutes.teacherSalesAssistants,
          pageBuilder: (context, state) => fadeThroughPage(
            context,
            key: state.pageKey,
            child: teacherRoute(() => teacher_routes.salesAssistants()),
          ),
        ),
      ],
      if (galleryEnabled)
        GoRoute(
          path: AppRoutes.gallery,
          pageBuilder: (context, state) => fadeThroughPage(
            context,
            key: state.pageKey,
            child: GalleryScreen(entryId: state.uri.queryParameters['entry']),
          ),
        ),
    ],
  );
  return router;
}

const _signedOutPaths = <String>{
  AppRoutes.signIn,
  AppRoutes.signUp,
  AppRoutes.forgotPassword,
  AppRoutes.resetPassword,
};

/// Returns the location to move to, or null to stay. Never loops: every
/// target is a fixed point of the same function for that state.
///
/// With [purchaseEnabled] an assistant is confined to the sales requests
/// screen; without it an assistant is an ordinary student and `/teacher/sales`
/// is closed to everyone (S3-2, S3-7).
///
/// With [accessApp] signed-in staff are sent to [AppRoutes.webOnly] before any
/// role-specific rule, and students never see that page.
///
/// [from] is the `from` query of the requested URL (PAY-02): signed out on the
/// checkout page the student is sent to sign-in with it, and a signed-in
/// student on sign-in or sign-up goes there instead of home. Only a valid
/// checkout path counts ([safeReturnPath]); staff ignore it.
@visibleForTesting
String? authRedirect(
  AuthState state,
  String path, {
  required bool galleryEnabled,
  required bool purchaseEnabled,
  String? from,
  bool accessApp = false,
}) {
  if (state is AuthRecovery) {
    return path == AppRoutes.resetPassword ? null : AppRoutes.resetPassword;
  }
  // Nothing else is reachable until the device could be registered.
  if (state is AuthOffline) {
    // A checkout path waits here, to be resumed once registered.
    return path == AppRoutes.offline
        ? null
        : withReturnTo(AppRoutes.offline, safeReturnPath(path) ?? from);
  }
  if (state is AuthSignedOut &&
      (state.error?.code == ErrorCodes.linkExpired ||
          state.error?.code == ErrorCodes.linkOtherDevice)) {
    return path == AppRoutes.forgotPassword ? null : AppRoutes.forgotPassword;
  }
  if (accessApp && state is AuthSignedIn) {
    final onWebOnly = path == AppRoutes.webOnly;
    if (state.user.isStaff) return onWebOnly ? null : AppRoutes.webOnly;
    if (onWebOnly) return AppRoutes.home;
  }
  if (state is AuthSignedIn && purchaseEnabled && state.user.isAssistant) {
    return _isUnder(path, AppRoutes.teacherSalesRequests)
        ? null
        : AppRoutes.teacherSalesRequests;
  }
  if (state is AuthSignedIn &&
      !state.user.isTeacher &&
      (path == AppRoutes.teacher || path.startsWith('${AppRoutes.teacher}/'))) {
    return AppRoutes.home;
  }
  if (state is AuthSignedIn &&
      !purchaseEnabled &&
      _isUnder(path, AppRoutes.teacherSales)) {
    return AppRoutes.teacher;
  }
  if (galleryEnabled && path == AppRoutes.gallery) return null;
  if ((state is AuthSignedOut || state is AuthSignedIn) && _isPublic(path)) {
    return null;
  }
  return switch (state) {
    AuthUnknown() || AuthBusy() => null,
    AuthRecovery() || AuthOffline() => null,
    AuthSignedOut() =>
      _signedOutPaths.contains(path)
          ? null
          : withReturnTo(
              AppRoutes.signIn,
              safeReturnPath(
                path == AppRoutes.offline || path == AppRoutes.devices
                    ? from
                    : path,
              ),
            ),
    AuthConfirmationSent() || AuthResetLinkSent() =>
      path == AppRoutes.checkInbox ? null : AppRoutes.checkInbox,
    AuthDeviceGate() =>
      path == AppRoutes.devices
          ? null
          : withReturnTo(AppRoutes.devices, safeReturnPath(path) ?? from),
    AuthSignedIn(:final user) =>
      _signedOutPaths.contains(path) ||
              path == AppRoutes.checkInbox ||
              path == AppRoutes.devices ||
              path == AppRoutes.offline
          ? (user.isTeacher
                ? AppRoutes.teacher
                : _studentReturn(path, from, purchaseEnabled && !accessApp))
          : null,
  };
}

/// A student leaving sign-in, sign-up, the retry screen or the device gate
/// returns to the checkout they came from (PAY-02) when purchase is on;
/// otherwise home.
String _studentReturn(String path, String? from, bool purchaseOn) {
  final target =
      purchaseOn &&
          (path == AppRoutes.signIn ||
              path == AppRoutes.signUp ||
              path == AppRoutes.offline ||
              path == AppRoutes.devices)
      ? safeReturnPath(from)
      : null;
  return target ?? AppRoutes.home;
}

String galleryLocation(String id) =>
    Uri(path: AppRoutes.gallery, queryParameters: {'entry': id}).toString();

String _pathFor(AppShellDestination destination) => switch (destination) {
  AppShellDestination.home => AppRoutes.home,
  AppShellDestination.courses => AppRoutes.courses,
  AppShellDestination.skills => AppRoutes.skills,
  AppShellDestination.mockExams => AppRoutes.mockExams,
  AppShellDestination.profile => AppRoutes.profile,
};

/// The catalogue is browsable signed out, except the checkout page
/// (`/catalogue/<slug>/buy`), which needs a session.
bool _isUnder(String path, String base) =>
    path == base || path.startsWith('$base/');

bool _isPublic(String path) {
  if (path == AppRoutes.catalogue) return true;
  if (!path.startsWith('${AppRoutes.catalogue}/')) return false;
  final segments = Uri.parse(path).pathSegments;
  return !(segments.length == 3 && segments.last == 'buy');
}

class _DeferredNotesViewer extends StatefulWidget {
  const _DeferredNotesViewer({required this.topicId, required this.assetId});
  final String topicId;
  final String assetId;
  @override
  State<_DeferredNotesViewer> createState() => _DeferredNotesViewerState();
}

class _DeferredNotesViewerState extends State<_DeferredNotesViewer> {
  late Future<void> _loaded;
  @override
  void initState() {
    super.initState();
    _loaded = notes_viewer.loadLibrary();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _loaded,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return ShellBackFallback(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text("Couldn't load the notes viewer."),
                TextButton(
                  onPressed: () => setState(() {
                    _loaded = notes_viewer.loadLibrary();
                  }),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const ShellBackFallback(
          child: Center(child: CircularProgressIndicator()),
        );
      }
      return notes_viewer.NotesViewerScreen(
        topicId: widget.topicId,
        assetId: widget.assetId,
      );
    },
  );
}

class _DeferredVideoPlayer extends StatefulWidget {
  const _DeferredVideoPlayer({
    required this.topicId,
    required this.assetId,
    required this.onPrepareExit,
  });
  final String topicId;
  final String assetId;
  final ValueChanged<Future<void> Function()> onPrepareExit;
  @override
  State<_DeferredVideoPlayer> createState() => _DeferredVideoPlayerState();
}

class _DeferredVideoPlayerState extends State<_DeferredVideoPlayer> {
  late Future<void> _loaded;
  @override
  void initState() {
    super.initState();
    _loaded = video_player.loadLibrary();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _loaded,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return ShellBackFallback(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(VideoCopy.error(ErrorCodes.internal)),
                TextButton(
                  onPressed: () => setState(() {
                    _loaded = video_player.loadLibrary();
                  }),
                  child: const Text(VideoCopy.retry),
                ),
              ],
            ),
          ),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const ShellBackFallback(
          child: Center(child: CircularProgressIndicator()),
        );
      }
      return video_player.VideoPlayerScreen(
        onPrepareExit: widget.onPrepareExit,
        topicId: widget.topicId,
        assetId: widget.assetId,
      );
    },
  );
}

/// Loads every deferred route library for real, so routes later find them
/// loaded. Widget tests call it, with `preloadDeferredModules`, in
/// `setUpAll`: a deferred load can't reliably complete inside the tester's
/// fake async zone.
@visibleForTesting
Future<void> preloadDeferredRoutes() async {
  await teacher_routes.loadLibrary();
  await mock_routes.loadLibrary();
  await notes_viewer.loadLibrary();
  await video_player.loadLibrary();
}

String? _preserveCourseQuery(Uri previous, Uri next) {
  bool isCoursePath(String path) =>
      path == AppRoutes.courses || path.startsWith('${AppRoutes.courses}/');
  final course = previous.queryParameters['course'];
  if (course == null ||
      next.queryParameters.containsKey('course') ||
      !isCoursePath(previous.path) ||
      !isCoursePath(next.path)) {
    return null;
  }
  return next
      .replace(queryParameters: {...next.queryParameters, 'course': course})
      .toString();
}
