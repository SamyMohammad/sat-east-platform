import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/attempts/late_answers.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/mock/domain/entities/mock_entities.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_state.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_state.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_finished_view.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/review_question_card.dart';

import '../mock_report_fakes.dart';
import 'mock_exam_fixture.dart';

MockResult _result({
  String route = 'M2H',
  int? low = 560,
  int? high = 620,
  List<DomainScore> domains = const [
    DomainScore(domain: 'Algebra', correct: 9, total: 13),
    DomainScore(domain: 'Advanced Math', correct: 6, total: 13),
  ],
}) => MockResult(
  id: 'r1',
  route: route,
  rawM1: 18,
  rawM2: 15,
  estLow: low,
  estHigh: high,
  domains: domains,
);

Future<GoRouter> _pump(
  WidgetTester tester,
  FakeMockExamCubit cubit, {
  double width = 1280,
  double height = 800,
  MockReportCubit? report,
}) async {
  final reportCubit = report ?? fakeReportCubit(const MockReportLoading());
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/run',
    routes: [
      GoRoute(
        path: '/run',
        builder: (_, _) => Scaffold(
          body: MultiBlocProvider(
            providers: [
              BlocProvider<MockExamCubit>.value(value: cubit),
              BlocProvider<MockReportCubit>.value(value: reportCubit),
            ],
            child: const MockFinishedView(),
          ),
        ),
      ),
      GoRoute(
        path: '/mock-exams',
        builder: (_, _) => const Scaffold(body: Text('Hub destination')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
  );
  await tester.pump();
  return router;
}

FakeMockExamCubit _cubit(MockExamFinished state) {
  final cubit = fakeExamCubit(state);
  when(cubit.retryResult).thenAnswer((_) async {});
  return cubit;
}

void main() {
  testWidgets('MCK-01: finished loading shows the skeleton', (tester) async {
    await _pump(tester, _cubit(const MockExamFinished(resultId: 'r1')));
    expect(find.byType(AppSkeleton), findsOneWidget);
  });

  group('report below the score', () {
    final finished = MockExamFinished(resultId: 'r1', result: _result());

    testWidgets(
      'MCK-04: the report loading shows its skeleton under the score',
      (
        tester,
      ) async {
        await _pump(tester, _cubit(finished));
        expect(find.text('560\u2013620'), findsOneWidget);
        expect(find.byType(AppSkeleton), findsOneWidget);
        expect(find.byType(ReviewQuestionCard), findsNothing);
      },
    );

    testWidgets('MCK-04: a failed report keeps the score and retries', (
      tester,
    ) async {
      final report = fakeReportCubit(
        const MockReportFailed(AppError(ErrorCodes.network, 'socket boom')),
      );
      await _pump(tester, _cubit(finished), height: 2400, report: report);
      expect(find.text('560\u2013620'), findsOneWidget);
      expect(find.text(MockCopy.moduleCorrect(1, 18)), findsOneWidget);
      expect(find.byType(ErrorRetry), findsOneWidget);
      expect(find.textContaining('socket boom'), findsNothing);
      await tester.tap(find.text(MockCopy.retry));
      await tester.pump();
      verify(report.load).called(1);
    });

    testWidgets('MCK-04: the group headings start where the cards do', (
      tester,
    ) async {
      await _pump(
        tester,
        width: 1264,
        _cubit(finished),
        height: 4000,
        report: fakeReportCubit(MockReportLoaded(fakeMockReport())),
      );

      expect(
        tester.getTopLeft(find.text(MockCopy.missedHeading(2))).dx,
        tester.getTopLeft(find.byType(ReviewQuestionCard).first).dx,
      );
    });

    testWidgets('MCK-04: wrong cards come before correct ones, with labels', (
      tester,
    ) async {
      await _pump(
        tester,
        _cubit(finished),
        height: 4000,
        report: fakeReportCubit(MockReportLoaded(fakeMockReport())),
      );
      expect(find.text(MockCopy.missedHeading(2)), findsOneWidget);
      expect(find.text(MockCopy.correctHeading(3)), findsOneWidget);
      expect(find.text('By skill'), findsOneWidget);
      expect(find.text(MockCopy.reportQuestion(1, 1)), findsOneWidget);
      final wrong = tester.getTopLeft(find.text(MockCopy.missedHeading(2)));
      final right = tester.getTopLeft(find.text(MockCopy.correctHeading(3)));
      expect(wrong.dy, lessThan(right.dy));
      expect(
        tester.getTopLeft(find.text(MockCopy.reportQuestion(1, 2))).dy,
        lessThan(right.dy),
      );
    });

    testWidgets('MCK-04: a card shows the key and the explanation', (
      tester,
    ) async {
      await _pump(
        tester,
        _cubit(finished),
        report: fakeReportCubit(MockReportLoaded(fakeMockReport())),
      );
      expect(find.text('Correct answer'), findsWidgets);
      expect(find.text('Explanation'), findsWidgets);
      expect(find.text('Because.'), findsWidgets);
    });

    testWidgets('MCK-04: an all-correct report has no incorrect heading', (
      tester,
    ) async {
      await _pump(
        tester,
        _cubit(finished),
        report: fakeReportCubit(
          MockReportLoaded(fakeMockReport(missed: 0, correct: 2)),
        ),
      );
      expect(find.textContaining('Incorrect or unanswered'), findsNothing);
      expect(find.text(MockCopy.correctHeading(2)), findsOneWidget);
    });

    testWidgets('MCK-04: an all-wrong report has no correct heading', (
      tester,
    ) async {
      await _pump(
        tester,
        _cubit(finished),
        report: fakeReportCubit(
          MockReportLoaded(fakeMockReport(correct: 0)),
        ),
      );
      expect(find.textContaining('Correct ('), findsNothing);
      expect(find.text(MockCopy.missedHeading(2)), findsOneWidget);
    });

    testWidgets('MCK-04: the back button appears once at the top and works', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        _cubit(finished),
        report: fakeReportCubit(MockReportLoaded(fakeMockReport())),
      );
      expect(find.text(MockCopy.backToHub), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(MockCopy.backToHub)).dy,
        lessThan(tester.getTopLeft(find.text(MockCopy.reportTitle(null))).dy),
      );
      await tester.tap(find.text(MockCopy.backToHub));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/mock-exams');
    });

    testWidgets(
      'MCK-04: 44 questions at 360 px mount lazily without overflow',
      (
        tester,
      ) async {
        await _pump(
          tester,
          _cubit(finished),
          width: 360,
          height: 1600,
          report: fakeReportCubit(
            MockReportLoaded(fakeMockReport(missed: 14, correct: 30)),
          ),
        );
        expect(tester.takeException(), isNull);
        final mounted = find.byType(ReviewQuestionCard).evaluate().length;
        expect(mounted, greaterThan(0));
        expect(mounted, lessThan(44));
      },
    );
  });

  testWidgets('MCK-01: a loss names the module it belongs to', (
    tester,
  ) async {
    const lost = LateAnswers(notArrived: 2);
    await _pump(
      tester,
      _cubit(
        MockExamFinished(
          resultId: 'r1',
          result: _result(),
          lost: lost,
          lostModuleNo: 1,
        ),
      ),
    );
    expect(
      find.text(MockCopy.inModule(1, LearningCopy.lateAnswers(lost)!)),
      findsOneWidget,
    );
  });

  testWidgets('MCK-01: finished shows the estimated range', (tester) async {
    await _pump(
      tester,
      _cubit(MockExamFinished(resultId: 'r1', result: _result())),
    );
    expect(find.text(MockCopy.reportTitle(null)), findsOneWidget);
    expect(find.text('560\u2013620'), findsOneWidget);
    expect(find.text(MockCopy.estimateNote), findsOneWidget);
    expect(find.text(MockCopy.rangeUnavailable), findsNothing);
  });

  testWidgets('MCK-01: finished shows correct answers per module', (
    tester,
  ) async {
    await _pump(
      tester,
      _cubit(MockExamFinished(resultId: 'r1', result: _result())),
    );
    expect(find.text(MockCopy.moduleCorrect(1, 18)), findsOneWidget);
    expect(find.text(MockCopy.moduleCorrect(2, 15)), findsOneWidget);
  });

  for (final (low, high) in <(int?, int?)>[(null, null), (560, null)]) {
    testWidgets('MCK-01: finished without a full range ($low, $high)', (
      tester,
    ) async {
      await _pump(
        tester,
        _cubit(
          MockExamFinished(
            resultId: 'r1',
            result: _result(low: low, high: high),
          ),
        ),
      );
      expect(find.text(MockCopy.rangeUnavailable), findsOneWidget);
      expect(find.textContaining('\u2013'), findsNothing);
      expect(find.text(MockCopy.moduleCorrect(1, 18)), findsOneWidget);
      expect(find.text(MockCopy.moduleCorrect(2, 15)), findsOneWidget);
    });
  }

  for (final route in ['M2H', 'M2E', 'weird', '']) {
    testWidgets('MCK-01: finished route label for "$route"', (tester) async {
      await _pump(
        tester,
        _cubit(
          MockExamFinished(
            resultId: 'r1',
            result: _result(route: route),
          ),
        ),
      );
      expect(find.text(MockCopy.routeLabel(route)), findsOneWidget);
      expect(find.textContaining('M2'), findsNothing);
    });
  }

  test('MCK-01: route labels differ for hard and easy, unknown is safe', () {
    expect(MockCopy.routeLabel('M2H'), isNot(MockCopy.routeLabel('M2E')));
    expect(MockCopy.routeLabel('M2H'), contains('harder'));
    expect(MockCopy.routeLabel('M2E'), contains('easier'));
    expect(MockCopy.routeLabel('zzz'), isNotEmpty);
  });

  testWidgets('MCK-01: finished lists a row per domain', (tester) async {
    await _pump(
      tester,
      _cubit(MockExamFinished(resultId: 'r1', result: _result())),
    );
    expect(find.text('Algebra'), findsOneWidget);
    expect(find.text('9 / 13'), findsOneWidget);
    expect(find.text('Advanced Math'), findsOneWidget);
    expect(find.text('6 / 13'), findsOneWidget);
  });

  testWidgets('MCK-01: finished with no domains hides the section', (
    tester,
  ) async {
    await _pump(
      tester,
      _cubit(
        MockExamFinished(
          resultId: 'r1',
          result: _result(domains: const []),
        ),
      ),
    );
    expect(find.text(MockCopy.domainHeading), findsNothing);
  });

  testWidgets('MCK-01: a read failure shows safe copy and retries', (
    tester,
  ) async {
    final cubit = _cubit(
      const MockExamFinished(
        resultId: 'r1',
        resultError: AppError(ErrorCodes.network, 'socket boom'),
      ),
    );
    final router = await _pump(tester, cubit);
    expect(find.byType(ErrorRetry), findsOneWidget);
    expect(find.text(MockCopy.errorBody(ErrorCodes.network)), findsOneWidget);
    expect(find.textContaining('socket boom'), findsNothing);
    await tester.tap(find.text(MockCopy.retry));
    await tester.pump();
    verify(cubit.retryResult).called(1);
    await tester.tap(find.text(MockCopy.backToHub));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/mock-exams');
  });

  testWidgets('MCK-01: Back to mock exams goes to the hub', (tester) async {
    final router = await _pump(
      tester,
      _cubit(MockExamFinished(resultId: 'r1', result: _result())),
    );
    await tester.tap(find.text(MockCopy.backToHub));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/mock-exams');
  });

  testWidgets('MCK-01: finished fits 360 px', (tester) async {
    await _pump(
      tester,
      _cubit(MockExamFinished(resultId: 'r1', result: _result())),
      width: 360,
    );
    expect(find.text('560\u2013620'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
