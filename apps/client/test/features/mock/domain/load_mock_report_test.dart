import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/attempt_review/domain/entities/attempt_review.dart';
import 'package:sat_east_client/features/mock/domain/entities/mock_entities.dart';
import 'package:sat_east_client/features/mock/domain/entities/mock_report.dart';
import 'package:sat_east_client/features/mock/domain/usecases/load_mock_report.dart';

import '../mock_fakes.dart';
import '../mock_report_fakes.dart';

void main() {
  late FakeMockRepository mock;
  late FakeAttemptReviewRepository reviews;
  late LoadMockReport load;

  setUp(() {
    mock = FakeMockRepository();
    reviews = FakeAttemptReviewRepository()
      ..results['attempt-1'] = Success(
        fakeReview(questions: [reviewQuestion('a1', correct: false)]),
      )
      ..results['attempt-2'] = Success(
        fakeReview(questions: [reviewQuestion('b1', correct: true)]),
      );
    load = LoadMockReport(mock, reviews);
  });

  AppError error(Result<MockReport> r) => (r as Failure<MockReport>).error;

  test('MCK-04: merges both module reviews', () async {
    final result = await load(fakeGroupId);
    final report = (result as Success<MockReport>).value;
    expect(mock.moduleAttemptsCalls, [fakeGroupId]);
    expect(reviews.calls, unorderedEquals(['attempt-1', 'attempt-2']));
    expect(report.missed.single.moduleNo, 1);
    expect(report.correct.single.moduleNo, 2);
  });

  test('MCK-04: the report carries the mock number from the hub', () async {
    mock.hubResult = const Success(
      MockHub(
        passedTopics: 3,
        activeGroup: null,
        forms: [
          MockHubForm(
            formNo: 4,
            k: 2,
            need: 1,
            state: MockFormState.finished,
            groupId: fakeGroupId,
          ),
        ],
      ),
    );
    final report = ((await load(fakeGroupId)) as Success<MockReport>).value;
    expect(report.mockNumber, 2);
  });

  test('MCK-04: a failed hub lookup still builds the report', () async {
    mock.hubResult = const Failure(AppError(ErrorCodes.network));
    final report = ((await load(fakeGroupId)) as Success<MockReport>).value;
    expect(report.mockNumber, isNull);
  });

  testWidgets('MCK-04: a hung mock number lookup does not hold the report', (
    tester,
  ) async {
    mock.hubGate = Completer<void>();
    MockReport? report;
    unawaited(
      load(
        fakeGroupId,
      ).then((r) => report = (r as Success<MockReport>).value),
    );
    await tester.pump(const Duration(seconds: 4));
    expect(report, isNotNull);
    expect(report!.mockNumber, isNull);
  });

  test('GRD-04: a regraded module review still builds the report', () async {
    reviews.results['attempt-1'] = const Success(
      AttemptReview(
        scoreRaw: 1,
        scoreTotal: 1,
        scorePct: 100,
        keysVisible: true,
        questions: [],
        regraded: RegradedFrom(raw: 0, pct: 0),
      ),
    );
    final result = await load(fakeGroupId);
    expect(result, isA<Success<MockReport>>());
  });

  test(
    'MCK-04: modules are numbered by their attempt, not list order',
    () async {
      mock.moduleAttemptsResult = const Success([
        MockModuleAttempt(moduleNo: 2, attemptId: 'attempt-2'),
        MockModuleAttempt(moduleNo: 1, attemptId: 'attempt-1'),
      ]);
      final report = ((await load(fakeGroupId)) as Success<MockReport>).value;
      expect(report.missed.single.question.id, 'a1');
      expect(report.missed.single.moduleNo, 1);
    },
  );

  test(
    'MCK-04: an attempts failure is returned and no review is loaded',
    () async {
      mock.moduleAttemptsResult = const Failure(AppError(ErrorCodes.network));
      expect(error(await load(fakeGroupId)).code, ErrorCodes.network);
      expect(reviews.calls, isEmpty);
    },
  );

  for (final attempts in <List<MockModuleAttempt>>[
    const [],
    const [MockModuleAttempt(moduleNo: 1, attemptId: 'attempt-1')],
    const [MockModuleAttempt(moduleNo: 2, attemptId: 'attempt-2')],
    const [
      MockModuleAttempt(moduleNo: 1, attemptId: 'attempt-1'),
      MockModuleAttempt(moduleNo: 1, attemptId: 'attempt-2'),
    ],
  ]) {
    test(
      'MCK-04: ${attempts.length} attempts without modules 1 and 2 is internal',
      () async {
        mock.moduleAttemptsResult = Success(attempts);
        expect(error(await load(fakeGroupId)).code, ErrorCodes.internal);
        expect(reviews.calls, isEmpty);
      },
    );
  }

  test('MCK-04: a module 1 review failure is returned', () async {
    reviews.results['attempt-1'] = const Failure(
      AppError(ErrorCodes.forbidden),
    );
    expect(error(await load(fakeGroupId)).code, ErrorCodes.forbidden);
  });

  test('MCK-04: a module 2 review failure is returned', () async {
    reviews.results['attempt-2'] = const Failure(AppError(ErrorCodes.network));
    expect(error(await load(fakeGroupId)).code, ErrorCodes.network);
  });

  test('MCK-04: when both reviews fail, module 1 wins', () async {
    reviews.results['attempt-1'] = const Failure(
      AppError(ErrorCodes.forbidden),
    );
    reviews.results['attempt-2'] = const Failure(AppError(ErrorCodes.network));
    expect(error(await load(fakeGroupId)).code, ErrorCodes.forbidden);
  });
}
