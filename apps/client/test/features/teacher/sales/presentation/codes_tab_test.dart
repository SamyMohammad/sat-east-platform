import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/code_batch_view.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/codes_tab.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';

import '../../course_builder/builder_fixtures.dart';
import '../codes_fixtures.dart';

late FakeActivationCodesRepository repo;
late FakeBuilderRepository courses;

Future<GoRouter> _pump(WidgetTester tester, {required double width}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/teacher/sales/codes',
    routes: [
      GoRoute(
        path: '/teacher/sales/codes',
        builder: (_, _) => const Scaffold(body: CodesTab()),
      ),
      GoRoute(
        path: '/teacher/sales/codes/:batchId',
        builder: (_, state) => Scaffold(
          body: CodeBatchView(batchId: state.pathParameters['batchId']!),
        ),
      ),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
  });
  await tester.pumpWidget(
    MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
  );
  await tester.pumpAndSettle();
  return router;
}

String _path(GoRouter router) => router.routeInformationProvider.value.uri.path;

Finder _key(String key) => find.byKey(Key(key));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String key, String text) async {
  final finder = _key(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.enterText(finder, text);
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String title) async {
  await _tap(tester, _key('codes-course'));
  await tester.tap(find.text(title).last);
  await tester.pumpAndSettle();
}

Future<void> _openDialog(WidgetTester tester) =>
    _tap(tester, _key('codes-generate'));

void main() {
  setUp(() {
    repo = FakeActivationCodesRepository()
      ..firstPage = pageOf(
        rows: [
          batchJson(),
          batchJson(
            id: 'b2',
            extra: {'note': null, 'redeemed_count': 0, 'code_count': 3},
          ),
        ],
        total: 2,
      );
    courses = FakeBuilderRepository();
    registerCodesFakes(repository: repo, courses: courses);
  });
  tearDown(unregisterCodesFakes);

  for (final width in [360.0, 1280.0]) {
    group('PAY-06 at ${width.toInt()}', () {
      testWidgets('PAY-06: lists the batches', (tester) async {
        await _pump(tester, width: width);
        expect(find.text('Spring class'), findsOneWidget);
        expect(find.text('7 of 25 redeemed'), findsOneWidget);
        expect(find.text('SAT Math'), findsNWidgets(2));
        expect(find.text('5 Dec 2026'), findsNWidgets(2));
        expect(find.text('No label'), findsOneWidget);
        expect(find.text('0 of 3 redeemed'), findsOneWidget);
        expect(find.text('1–2 of 2'), findsOneWidget);
      });

      testWidgets('PAY-06: shows a skeleton while loading', (tester) async {
        repo.listGate = Completer();
        tester.view.physicalSize = Size(width, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: CodesTab()),
          ),
        );
        await tester.pump();
        expect(find.byType(AppSkeleton), findsOneWidget);
        repo.listGate!.complete(Success(pageOf(rows: [], total: 0)));
        await tester.pumpAndSettle();
      });

      testWidgets('PAY-06: an empty list says so', (tester) async {
        repo.firstPage = pageOf(rows: [], total: 0);
        await _pump(tester, width: width);
        expect(find.text('No code batches yet'), findsOneWidget);
        expect(_key('codes-generate'), findsOneWidget);
      });

      testWidgets('PAY-06: an error can be retried', (tester) async {
        repo.listError = const AppError(ErrorCodes.network);
        await _pump(tester, width: width);
        expect(find.text("Couldn't load code batches"), findsOneWidget);
        repo.listError = null;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('Spring class'), findsOneWidget);
      });

      testWidgets('PAY-06: pages through the batches', (tester) async {
        repo
          ..pages[1] = pageOf(total: 21)
          ..pages[2] = pageOf(
            rows: [
              batchJson(id: 'b21', extra: {'note': 'Last one'}),
            ],
            total: 21,
            page: 2,
          );
        await _pump(tester, width: width);
        expect(find.text('1–1 of 21'), findsOneWidget);
        await _tap(tester, find.byTooltip('Next page'));
        expect(find.text('Last one'), findsOneWidget);
        expect(find.text('21–21 of 21'), findsOneWidget);
        expect(repo.listCalls, [1, 2]);
        await _tap(tester, find.byTooltip('Previous page'));
        expect(repo.listCalls, [1, 2, 1]);
      });

      testWidgets('PAY-06: tapping a batch opens its page', (tester) async {
        final router = await _pump(tester, width: width);
        await _tap(tester, _key('code-batch-b2'));
        expect(_path(router), '/teacher/sales/codes/b2');
        expect(repo.batchCalls, ['b2']);
        expect(find.text('Back to codes'), findsOneWidget);
      });

      testWidgets('PAY-06: generating opens the new batch page', (
        tester,
      ) async {
        final router = await _pump(tester, width: width);
        await _openDialog(tester);
        await _choose(tester, 'SAT Math');
        await _enter(tester, 'codes-count', '12');
        await _enter(tester, 'codes-label', '  Spring class  ');
        await _tap(tester, _key('codes-submit'));
        expect(repo.generated.single, (
          courseId: 'c1',
          count: 12,
          label: 'Spring class',
        ));
        expect(_path(router), '/teacher/sales/codes/b-new');
        expect(repo.batchCalls, ['b-new']);
      });

      testWidgets('PAY-06: a barrier tap cannot close the dialog mid-call', (
        tester,
      ) async {
        final gate = Completer<Result<String>>();
        repo.generateGate = gate;
        final router = await _pump(tester, width: width);
        await _openDialog(tester);
        await _choose(tester, 'SAT Math');
        await _enter(tester, 'codes-count', '3');
        await _enter(tester, 'codes-label', 'x');
        await tester.ensureVisible(_key('codes-submit'));
        await tester.tap(_key('codes-submit'));
        await tester.pump();
        await tester.tapAt(const Offset(2, 2));
        await tester.pump(const Duration(milliseconds: 500));
        expect(_key('codes-submit'), findsOneWidget);
        gate.complete(const Success('b-new'));
        await tester.pumpAndSettle();
        expect(_key('codes-submit'), findsNothing);
        expect(_path(router), '/teacher/sales/codes/b-new');
      });

      testWidgets('PAY-06: a barrier tap closes an idle dialog', (
        tester,
      ) async {
        await _pump(tester, width: width);
        await _openDialog(tester);
        expect(_key('codes-submit'), findsOneWidget);
        await tester.tapAt(const Offset(2, 2));
        await tester.pumpAndSettle();
        expect(_key('codes-submit'), findsNothing);
        expect(repo.generated, isEmpty);
      });

      testWidgets('PAY-06: a draft course shows the publish note', (
        tester,
      ) async {
        await _pump(tester, width: width);
        await _openDialog(tester);
        expect(_key('codes-draft-note'), findsNothing);
        await _choose(tester, 'EST Math (draft)');
        expect(
          find.text('Students can redeem these after you publish the course.'),
          findsOneWidget,
        );
        await _choose(tester, 'SAT Math');
        expect(_key('codes-draft-note'), findsNothing);
      });

      testWidgets('PAY-06: each invalid field is explained', (tester) async {
        await _pump(tester, width: width);
        await _openDialog(tester);
        await _tap(tester, _key('codes-submit'));
        expect(repo.generated, isEmpty);
        expect(find.text('Choose a course.'), findsOneWidget);
        expect(find.text('Enter a whole number from 1 to 100.'), findsOne);
        expect(find.text('Enter a label.'), findsOneWidget);
      });

      for (final count in ['0', '101']) {
        testWidgets('PAY-06: count $count is refused', (tester) async {
          await _pump(tester, width: width);
          await _openDialog(tester);
          await _choose(tester, 'SAT Math');
          await _enter(tester, 'codes-count', count);
          await _enter(tester, 'codes-label', 'x');
          await _tap(tester, _key('codes-submit'));
          expect(repo.generated, isEmpty);
          expect(find.text('Enter a whole number from 1 to 100.'), findsOne);
        });
      }

      testWidgets('PAY-06: the limit comes from the server', (tester) async {
        repo.firstPage = pageOf(maxCount: 40);
        await _pump(tester, width: width);
        await _openDialog(tester);
        await _choose(tester, 'SAT Math');
        await _enter(tester, 'codes-count', '41');
        await _enter(tester, 'codes-label', 'x');
        await _tap(tester, _key('codes-submit'));
        expect(repo.generated, isEmpty);
        expect(find.text('Enter a whole number from 1 to 40.'), findsOne);
      });

      testWidgets('PAY-06: the label stops at 120 characters', (tester) async {
        await _pump(tester, width: width);
        await _openDialog(tester);
        await _enter(tester, 'codes-label', 'x' * 130);
        final field = tester.widget<TextField>(_key('codes-label'));
        expect(field.controller!.text.length, 120);
      });

      testWidgets('PAY-06: a lost answer keeps the input and refreshes', (
        tester,
      ) async {
        repo.generateResult = const Failure(AppError(ErrorCodes.network));
        await _pump(tester, width: width);
        await _openDialog(tester);
        await _choose(tester, 'SAT Math');
        await _enter(tester, 'codes-count', '5');
        await _enter(tester, 'codes-label', 'Spring class');
        final reads = repo.listCalls.length;
        await _tap(tester, _key('codes-submit'));
        expect(
          find.descendant(
            of: _key('codes-generate-error'),
            matching: find.text(
              "We couldn't confirm this. Check the list before you try "
              'again.',
            ),
          ),
          findsOneWidget,
        );
        expect(repo.listCalls.length, reads + 1);
        expect(
          tester.widget<TextField>(_key('codes-count')).controller!.text,
          '5',
        );
        expect(
          tester.widget<TextField>(_key('codes-label')).controller!.text,
          'Spring class',
        );
      });

      testWidgets('PAY-06: an internal failure is also unconfirmed', (
        tester,
      ) async {
        repo.generateResult = const Failure(AppError(ErrorCodes.internal));
        await _pump(tester, width: width);
        await _openDialog(tester);
        await _choose(tester, 'SAT Math');
        await _enter(tester, 'codes-count', '5');
        await _enter(tester, 'codes-label', 'x');
        final reads = repo.listCalls.length;
        await _tap(tester, _key('codes-submit'));
        expect(find.textContaining("We couldn't confirm this"), findsOne);
        expect(repo.listCalls.length, reads + 1);
      });

      testWidgets('PAY-06: another failure does not refresh the list', (
        tester,
      ) async {
        repo.generateResult = const Failure(AppError(ErrorCodes.forbidden));
        await _pump(tester, width: width);
        await _openDialog(tester);
        await _choose(tester, 'SAT Math');
        await _enter(tester, 'codes-count', '5');
        await _enter(tester, 'codes-label', 'x');
        final reads = repo.listCalls.length;
        await _tap(tester, _key('codes-submit'));
        expect(_key('codes-generate-error'), findsOneWidget);
        expect(repo.listCalls.length, reads);
      });

      testWidgets('PAY-06: a failed course list shows a retry', (tester) async {
        courses.courses = const Failure(AppError(ErrorCodes.network));
        await _pump(tester, width: width);
        await _openDialog(tester);
        expect(find.text("Couldn't load the courses."), findsOneWidget);
        courses.courses = Success(builderCourses);
        await _tap(tester, find.text('Try again').last);
        expect(find.text("Couldn't load the courses."), findsNothing);
        expect(_key('codes-course'), findsOneWidget);
      });

      testWidgets('PAY-06: cancelling generates nothing', (tester) async {
        await _pump(tester, width: width);
        await _openDialog(tester);
        await _tap(tester, find.text('Cancel'));
        expect(repo.generated, isEmpty);
        expect(_key('codes-submit'), findsNothing);
      });
    });
  }
}
