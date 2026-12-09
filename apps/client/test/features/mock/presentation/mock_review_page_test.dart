import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_review_page.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/exam_bar.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/question_navigator.dart';

import 'mock_exam_fixture.dart';

LoadingButton _submitButton(WidgetTester tester) =>
    tester.widget<LoadingButton>(
      find.widgetWithText(LoadingButton, MockCopy.submitModuleN(1)).first,
    );

void main() {
  testWidgets('MCK-01: review shows title, count and intro', (tester) async {
    final cubit = fakeExamCubit(
      fixtureModule(answers: const {'q1': 'B', 'q2': ' '}, reviewOpen: true),
    );
    await pumpExamWidget(tester, cubit, const MockReviewPage());
    expect(find.text(MockCopy.reviewTitle(1)), findsOneWidget);
    expect(find.text(MockCopy.answeredOf(1, 3)), findsOneWidget);
    expect(find.text(MockCopy.reviewIntro), findsOneWidget);
  });

  testWidgets('MCK-01: review keeps the exam timer visible', (tester) async {
    final cubit = fakeExamCubit(fixtureModule(reviewOpen: true));
    await pumpExamWidget(tester, cubit, const MockReviewPage());
    final bar = tester.widget<ExamBar>(find.byType(ExamBar));
    expect(bar.remaining, const Duration(minutes: 10));
    expect(bar.timeBudget, const Duration(minutes: 35));
    expect(find.text('10:00'), findsOneWidget);
    expect(find.text(MockCopy.reference), findsOneWidget);
  });

  testWidgets('MCK-01: review grid shows answered and marked questions', (
    tester,
  ) async {
    final cubit = fakeExamCubit(
      fixtureModule(
        index: 1,
        answers: const {'q1': 'B'},
        marked: const {'q3'},
        reviewOpen: true,
      ),
    );
    await pumpExamWidget(tester, cubit, const MockReviewPage());
    final grid = tester.widget<QuestionNavigatorGrid>(
      find.byType(QuestionNavigatorGrid),
    );
    expect(grid.total, 3);
    expect(grid.index, 1);
    expect(grid.answered, {0});
    expect(grid.marked, {2});
  });

  testWidgets('MCK-01: tapping a question jumps to it and closes review', (
    tester,
  ) async {
    final cubit = fakeExamCubit(fixtureModule(reviewOpen: true));
    await pumpExamWidget(tester, cubit, const MockReviewPage());
    await tester.tap(find.byKey(const ValueKey('nav-cell-2')));
    await tester.pump();
    verify(() => cubit.goTo(2)).called(1);
    verify(cubit.closeReview).called(1);
  });

  testWidgets('MCK-01: Back to questions closes review', (tester) async {
    final cubit = fakeExamCubit(fixtureModule(reviewOpen: true));
    await pumpExamWidget(tester, cubit, const MockReviewPage());
    await tester.tap(find.text(MockCopy.backToQuestions));
    await tester.pump();
    verify(cubit.closeReview).called(1);
  });

  for (final (answers, unanswered) in <(Map<String, String?>, int)>[
    (const {'q1': 'A', 'q2': '7', 'q3': 'B'}, 0),
    (const {'q1': 'A', 'q2': '7'}, 1),
    (const <String, String?>{}, 3),
  ]) {
    testWidgets('MCK-01: submit confirms with $unanswered unanswered', (
      tester,
    ) async {
      final cubit = fakeExamCubit(
        fixtureModule(answers: answers, reviewOpen: true),
      );
      await pumpExamWidget(tester, cubit, const MockReviewPage());
      await tester.tap(find.text(MockCopy.submitModuleN(1)));
      await tester.pumpAndSettle();
      expect(find.text(MockCopy.confirmBody(unanswered)), findsOneWidget);
      verifyNever(cubit.submitModule);
      await tester.tap(find.text(MockCopy.submitModuleN(1)).last);
      await tester.pumpAndSettle();
      verify(cubit.submitModule).called(1);
    });
  }

  testWidgets('MCK-01: cancelling the confirm does not submit', (tester) async {
    final cubit = fakeExamCubit(fixtureModule(reviewOpen: true));
    await pumpExamWidget(tester, cubit, const MockReviewPage());
    await tester.tap(find.text(MockCopy.submitModuleN(1)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep working'));
    await tester.pumpAndSettle();
    expect(find.text(MockCopy.confirmBody(3)), findsNothing);
    verifyNever(cubit.submitModule);
  });

  testWidgets('MCK-01: review is disabled while submitting', (tester) async {
    final cubit = fakeExamCubit(
      fixtureModule(reviewOpen: true, submitting: true),
    );
    await pumpExamWidget(tester, cubit, const MockReviewPage());
    expect(_submitButton(tester).onPressed, isNull);
    final grid = tester.widget<QuestionNavigatorGrid>(
      find.byType(QuestionNavigatorGrid),
    );
    expect(grid.onJumpTo, isNull);
    await tester.tap(find.text(MockCopy.backToQuestions), warnIfMissed: false);
    await tester.pump();
    verifyNever(cubit.closeReview);
  });

  testWidgets('MCK-01: no submit dialog once time is up', (tester) async {
    final cubit = fakeExamCubit(
      fixtureModule(reviewOpen: true, remaining: Duration.zero),
    );
    await pumpExamWidget(tester, cubit, const MockReviewPage());
    expect(_submitButton(tester).onPressed, isNull);
  });

  testWidgets('MCK-01: review fits a 360 px phone', (tester) async {
    final cubit = fakeExamCubit(fixtureModule(reviewOpen: true));
    await pumpExamWidget(tester, cubit, const MockReviewPage(), width: 360);
    expect(find.text(MockCopy.reviewTitle(1)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
