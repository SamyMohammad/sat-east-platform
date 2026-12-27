import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/attempts/late_answers.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_state.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_gap_view.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

import '../mock_fakes.dart';
import 'mock_exam_fixture.dart';

MockExamGap _gap({
  Duration remaining = const Duration(minutes: 4, seconds: 5),
  bool startingModule2 = false,
  AppError? error,
}) => MockExamGap(
  groupId: fakeGroupId,
  gapUntil: fixtureServerNow.add(remaining),
  remaining: remaining,
  startingModule2: startingModule2,
  error: error,
);

LoadingButton _startButton(WidgetTester tester) => tester.widget<LoadingButton>(
  find.widgetWithText(LoadingButton, MockCopy.gapStart),
);

void main() {
  testWidgets('MCK-01: gap shows title, body and the countdown', (
    tester,
  ) async {
    await pumpExamWidget(tester, fakeExamCubit(_gap()), const MockGapView());
    expect(find.text(MockCopy.gapTitle(1)), findsOneWidget);
    expect(find.text(MockCopy.gapBody), findsOneWidget);
    expect(find.text(MockCopy.gapCountdown), findsOneWidget);
    expect(find.text('04:05'), findsOneWidget);
  });

  testWidgets('MCK-01: gap countdown follows each tick', (tester) async {
    final stream = StreamController<MockExamState>();
    addTearDown(stream.close);
    final cubit = fakeExamCubit(_gap(), stream: stream.stream);
    await pumpExamWidget(tester, cubit, const MockGapView());
    stream.add(_gap(remaining: const Duration(minutes: 4, seconds: 4)));
    await tester.pump();
    await tester.pump();
    expect(find.text('04:04'), findsOneWidget);
    expect(find.text('04:05'), findsNothing);
  });

  testWidgets('MCK-01: the break says which answers never arrived', (
    tester,
  ) async {
    const lost = LateAnswers(saved: 5, notArrived: 2);
    final state = MockExamGap(
      groupId: fakeGroupId,
      gapUntil: fixtureServerNow,
      remaining: const Duration(minutes: 4),
      lost: lost,
    );
    await pumpExamWidget(tester, fakeExamCubit(state), const MockGapView());
    expect(find.text(LearningCopy.lateAnswers(lost)!), findsOneWidget);
  });

  testWidgets('MCK-01: Start module 2 now calls the cubit', (tester) async {
    final cubit = fakeExamCubit(_gap());
    await pumpExamWidget(tester, cubit, const MockGapView());
    expect(_startButton(tester).isLoading, isFalse);
    await tester.tap(find.text(MockCopy.gapStart));
    await tester.pump();
    verify(cubit.startModule2).called(1);
  });

  testWidgets('MCK-01: the start button is busy while module 2 starts', (
    tester,
  ) async {
    await pumpExamWidget(
      tester,
      fakeExamCubit(_gap(startingModule2: true)),
      const MockGapView(),
    );
    expect(_startButton(tester).isLoading, isTrue);
  });

  testWidgets('MCK-01: a start error shows safe copy and retries', (
    tester,
  ) async {
    final cubit = fakeExamCubit(
      _gap(error: const AppError(ErrorCodes.network, 'socket boom')),
    );
    await pumpExamWidget(tester, cubit, const MockGapView());
    expect(find.text(MockCopy.errorBody(ErrorCodes.network)), findsOneWidget);
    expect(find.textContaining('socket boom'), findsNothing);
    await tester.tap(find.text(MockCopy.retry));
    await tester.pump();
    verify(cubit.startModule2).called(1);
  });

  testWidgets('MCK-01: gap shows no score or route', (tester) async {
    await pumpExamWidget(tester, fakeExamCubit(_gap()), const MockGapView());
    expect(
      find.textContaining(
        RegExp('score|route|hard|easy', caseSensitive: false),
      ),
      findsNothing,
    );
  });

  testWidgets('MCK-01: gap fits a 360 px phone', (tester) async {
    await pumpExamWidget(
      tester,
      fakeExamCubit(_gap(error: const AppError(ErrorCodes.network))),
      const MockGapView(),
      width: 360,
    );
    expect(find.text(MockCopy.gapStart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
