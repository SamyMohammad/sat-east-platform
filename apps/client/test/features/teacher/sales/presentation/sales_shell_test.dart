import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/teacher/review/presentation/cubit/review_counts_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/sales_count_cubit.dart';
import 'package:sat_east_client/features/teacher/shell/teacher_bottom_navigation.dart';
import 'package:sat_east_client/features/teacher/shell/teacher_shell.dart';

import '../../review/review_fixtures.dart';
import '../sales_fixtures.dart';

class _MockAuthCubit extends MockCubit<AuthState> implements AuthCubit {}

Future<GoRouter> _pump(
  WidgetTester tester, {
  required double width,
  String location = '/teacher/sales/requests',
  bool purchase = true,
  bool assistant = false,
  AuthCubit? auth,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 800);
  addTearDown(tester.view.reset);
  Widget shell(String label) => TeacherShell(
    purchaseEnabled: purchase,
    assistant: assistant,
    child: Text(label),
  );
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Text('Student app')),
      GoRoute(path: '/teacher', builder: (_, _) => shell('Builder body')),
      GoRoute(
        path: '/teacher/review',
        builder: (_, _) => shell('Review body'),
      ),
      GoRoute(
        path: '/teacher/sales/requests',
        builder: (_, _) => shell('Requests body'),
      ),
      GoRoute(
        path: '/teacher/sales/prices',
        builder: (_, _) => shell('Prices body'),
      ),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
  });
  Widget app = MaterialApp.router(
    theme: AppTheme.light(),
    routerConfig: router,
  );
  if (auth != null) {
    app = BlocProvider<AuthCubit>.value(value: auth, child: app);
  }
  await tester.pumpWidget(app);
  await tester.pumpAndSettle();
  return router;
}

void main() {
  late FakeReviewRepository review;
  late FakeSalesRepository sales;
  setUp(() {
    review = FakeReviewRepository();
    sales = FakeSalesRepository();
    registerReviewFakes(repository: review);
    registerSalesFakes(repository: sales);
  });
  tearDown(() async {
    await unregisterReviewFakes();
    await unregisterSalesFakes();
  });

  testWidgets(
    'PAY-03: the teacher sidebar lists Sales with the pending count',
    (
      tester,
    ) async {
      sales.pendingValue = 3;
      await _pump(tester, width: 1280, location: '/teacher');
      expect(find.widgetWithText(ListTile, 'Sales'), findsOneWidget);
      final tile = find.widgetWithText(ListTile, 'Sales');
      expect(
        find.descendant(of: tile, matching: find.text('3')),
        findsOneWidget,
      );
      // Sales comes after Review.
      expect(
        tester.getTopLeft(tile).dy,
        greaterThan(
          tester.getTopLeft(find.widgetWithText(ListTile, 'Review')).dy,
        ),
      );
    },
  );

  testWidgets('PAY-03: Sales is selected on its routes and nothing else is', (
    tester,
  ) async {
    await _pump(tester, width: 1280);
    bool selected(String name) =>
        tester.widget<ListTile>(find.widgetWithText(ListTile, name)).selected;
    expect(selected('Sales'), isTrue);
    for (final other in [
      'Course builder',
      'Settings',
      'Questions',
      'Mock exams',
      'Review',
    ]) {
      expect(selected(other), isFalse, reason: other);
    }
  });

  testWidgets('PAY-03: tapping Sales opens the requests route', (tester) async {
    final router = await _pump(tester, width: 1280, location: '/teacher');
    await tester.tap(find.widgetWithText(ListTile, 'Sales'));
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      '/teacher/sales/requests',
    );
  });

  testWidgets('PAY-03: the badge hides at zero and when the count fails', (
    tester,
  ) async {
    sales.pendingValue = 0;
    await _pump(tester, width: 1280);
    expect(find.byType(Badge), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    sales.pendingError = const AppError(ErrorCodes.network);
    await _pump(tester, width: 1280);
    expect(find.widgetWithText(ListTile, 'Sales'), findsOneWidget);
    expect(find.byType(Badge), findsNothing);
  });

  testWidgets('PAY-03: the badge refreshes when returning to the page', (
    tester,
  ) async {
    sales.pendingValue = 2;
    final router = await _pump(tester, width: 1280);
    expect(find.text('2'), findsOneWidget);
    final pushed = router.push<void>('/');
    await tester.pumpAndSettle();
    sales.pendingValue = 1;
    router.pop();
    await pushed;
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('PAY-03: descendants can refresh the badge', (tester) async {
    sales.pendingValue = 2;
    await _pump(tester, width: 1280);
    sales.pendingValue = 0;
    final context = tester.element(find.text('Requests body'));
    final cubit = context.read<SalesCountCubit>();
    await cubit.refresh();
    await tester.pumpAndSettle();
    expect(find.byType(Badge), findsNothing);
  });

  testWidgets('PAY-03: no Sales entry with purchase off', (tester) async {
    await _pump(tester, width: 1280, location: '/teacher', purchase: false);
    expect(find.widgetWithText(ListTile, 'Sales'), findsNothing);
    expect(sales.pendingCalls, 0);
  });

  testWidgets('PAY-03: on a narrow screen Sales is in the drawer only', (
    tester,
  ) async {
    sales.pendingValue = 1;
    final router = await _pump(tester, width: 360, location: '/teacher');
    expect(find.byType(TeacherBottomNavigation), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(TeacherBottomNavigation),
        matching: find.text('Sales'),
      ),
      findsNothing,
    );
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Sales'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'Sales'));
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      '/teacher/sales/requests',
    );
    // On a sales page the bottom navigation highlights nothing.
    expect(find.byType(TeacherBottomNavigation), findsOneWidget);
    expect(
      tester
          .widgetList<Semantics>(
            find.descendant(
              of: find.byType(TeacherBottomNavigation),
              matching: find.byType(Semantics),
            ),
          )
          .where((s) => s.properties.selected ?? false),
      isEmpty,
    );
  });

  test('PAY-03: bottom navigation selects nothing on /teacher/sales*', () {
    for (final path in [
      '/teacher/sales',
      '/teacher/sales/requests',
      '/teacher/sales/requests/o1',
      '/teacher/sales/prices',
      '/teacher/sales/assistants',
    ]) {
      expect(teacherDestinationIndex(path), -1, reason: path);
    }
    expect(teacherDestinationIndex('/teacher'), 0);
    expect(teacherDestinationIndex('/teacher/review'), 4);
    expect(
      teacherDestinations.every((d) => !d.$3.startsWith('/teacher/sales')),
      isTrue,
    );
  });

  for (final width in [360.0, 1280.0]) {
    group('ADM-08: assistant shell at $width', () {
      late _MockAuthCubit auth;
      setUp(() async {
        auth = _MockAuthCubit();
        when(auth.signOut).thenAnswer((_) async {});
        // An assistant must never construct the teacher-only counts cubit.
        await unregisterReviewFakes();
      });
      tearDown(() => registerReviewFakes(repository: review));

      testWidgets('shows Sales and sign out only', (tester) async {
        sales.pendingValue = 4;
        await _pump(tester, width: width, assistant: true, auth: auth);
        if (width < 1024) {
          await tester.tap(find.byTooltip('Open navigation menu'));
          await tester.pumpAndSettle();
        }
        expect(find.widgetWithText(ListTile, 'Sales'), findsOneWidget);
        expect(find.widgetWithText(ListTile, 'Sign out'), findsOneWidget);
        for (final hidden in [
          'Course builder',
          'Settings',
          'Questions',
          'Mock exams',
          'Review',
          'Back to app',
        ]) {
          expect(find.text(hidden), findsNothing, reason: hidden);
        }
        expect(find.byType(TeacherBottomNavigation), findsNothing);
        expect(
          find.descendant(
            of: find.widgetWithText(ListTile, 'Sales'),
            matching: find.text('4'),
          ),
          findsOneWidget,
        );
        final context = tester.element(find.text('Requests body'));
        expect(
          () => context.read<ReviewCountsCubit>(),
          throwsA(isA<Object>()),
        );
        expect(review.countCalls, 0);
      });

      testWidgets('sign out calls the AuthCubit', (tester) async {
        await _pump(tester, width: width, assistant: true, auth: auth);
        if (width < 1024) {
          await tester.tap(find.byTooltip('Open navigation menu'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.widgetWithText(ListTile, 'Sign out'));
        await tester.pump();
        verify(auth.signOut).called(1);
      });
    });
  }
}
