import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_state.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_state.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/screens/mock_exam_screen.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_data.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view_mode.dart';

import '../mock_fakes.dart';
import 'mock_exam_fixture.dart' show fakeReportCubit;

class _MockExamCubit extends MockCubit<MockExamState>
    implements MockExamCubit {}

final _serverNow = DateTime.utc(2026, 12, 6, 10);

MockExamModule _module({
  int index = 0,
  bool submitting = false,
  bool reviewOpen = false,
  AppError? saveError,
  AppError? submitError,
}) => MockExamModule(
  module: fakeModule(serverNow: _serverNow),
  remaining: const Duration(minutes: 10),
  index: index,
  answers: const {'q1': 'B', 'q2': '3/4'},
  marked: const {'q1'},
  eliminated: const {
    'q1': {'C'},
  },
  submitting: submitting,
  reviewOpen: reviewOpen,
  saveError: saveError,
  submitError: submitError,
);

_MockExamCubit _cubit(MockExamState state, {Stream<MockExamState>? stream}) {
  final cubit = _MockExamCubit();
  whenListen(
    cubit,
    stream ?? const Stream<MockExamState>.empty(),
    initialState: state,
  );
  when(cubit.start).thenAnswer((_) async {});
  when(cubit.submitModule).thenAnswer((_) async {});
  when(cubit.close).thenAnswer((_) async {});
  return cubit;
}

Future<GoRouter> _pump(
  WidgetTester tester,
  _MockExamCubit cubit, {
  bool screen = false,
  double width = 1280,
  void Function(Future<bool> Function() confirm)? onConfirmLeave,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/run',
    routes: [
      GoRoute(
        path: '/run',
        builder: (_, _) => screen
            ? MockExamScreen(
                groupId: fakeGroupId,
                onConfirmLeave: onConfirmLeave,
              )
            : Scaffold(
                body: MultiBlocProvider(
                  providers: [
                    BlocProvider<MockExamCubit>.value(value: cubit),
                    BlocProvider<MockReportCubit>.value(
                      value: fakeReportCubit(const MockReportLoading()),
                    ),
                  ],
                  child: const MockExamView(),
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
  await tester.pump(const Duration(milliseconds: 100));
  return router;
}

QuestionView _view(WidgetTester tester) =>
    tester.widget<QuestionView>(find.byType(QuestionView));

void main() {
  testWidgets('MCK-01: loading shows the shared skeleton', (tester) async {
    await _pump(tester, _cubit(const MockExamLoading()));
    expect(find.byType(AppSkeleton), findsOneWidget);
    expect(find.byType(QuestionView), findsNothing);
  });

  testWidgets('MCK-01: screen creates, starts and closes one cubit', (
    tester,
  ) async {
    final cubit = _cubit(_module());
    final groupIds = <String>[];
    getIt.registerFactoryParam<MockExamCubit, String, void>((groupId, _) {
      groupIds.add(groupId);
      return cubit;
    });
    addTearDown(() => getIt.unregister<MockExamCubit>());
    await _pump(tester, cubit, screen: true);
    expect(groupIds, [fakeGroupId]);
    verify(cubit.start).called(1);
    expect(find.byType(QuestionView), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    verify(cubit.close).called(1);
  });

  testWidgets('MCK-01: a failed load shows mock copy, retry and back to hub', (
    tester,
  ) async {
    final cubit = _cubit(
      const MockExamFailed(AppError(ErrorCodes.network, 'socket boom')),
    );
    final router = await _pump(tester, cubit);
    expect(find.text(MockCopy.errorTitle(ErrorCodes.network)), findsOneWidget);
    expect(find.text(MockCopy.errorBody(ErrorCodes.network)), findsOneWidget);
    expect(find.textContaining('socket boom'), findsNothing);
    await tester.tap(find.text(MockCopy.retry));
    await tester.pump();
    verify(cubit.start).called(1);
    await tester.tap(find.text(MockCopy.backToHub));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/mock-exams');
  });

  testWidgets('MCK-01: a second failure with another code updates the copy', (
    tester,
  ) async {
    final stream = StreamController<MockExamState>();
    addTearDown(stream.close);
    final cubit = _cubit(
      const MockExamFailed(AppError(ErrorCodes.network)),
      stream: stream.stream,
    );
    await _pump(tester, cubit);
    stream.add(const MockExamFailed(AppError(ErrorCodes.rateLimited)));
    await tester.pump();
    await tester.pump();
    expect(
      find.text(MockCopy.errorTitle(ErrorCodes.rateLimited)),
      findsOneWidget,
    );
  });

  testWidgets('MCK-01: loading then module swaps in the question view', (
    tester,
  ) async {
    final stream = StreamController<MockExamState>();
    addTearDown(stream.close);
    final cubit = _cubit(const MockExamLoading(), stream: stream.stream);
    await _pump(tester, cubit);
    expect(find.byType(AppSkeleton), findsOneWidget);
    stream.add(_module());
    await tester.pump();
    expect(find.byType(QuestionView), findsOneWidget);
    expect(find.byType(AppSkeleton), findsNothing);
  });

  testWidgets('MCK-01: module maps question, answers, marks and timer', (
    tester,
  ) async {
    final state = _module();
    await _pump(tester, _cubit(state));
    final view = _view(tester);
    final mode = view.mode as QuizMode;
    expect(view.title, 'Module 1');
    expect(view.question.id, 'q1');
    expect(view.question.label, 'Question 1');
    expect(view.question.stemMd, 'MCQ');
    expect(view.question.difficulty, isNull);
    expect(
      (view.question.kind as McqKind).choices.map((c) => (c.label, c.md)),
      [('A', '1'), ('B', '2'), ('C', '3'), ('D', '4')],
    );
    expect(view.answer.selected, 'B');
    expect(view.answer.sprText, '');
    expect(view.answer.marked, isTrue);
    expect(view.answer.eliminated, {'C'});
    expect(view.submitLabel, 'Submit module 1');
    expect(mode.title, 'Module 1');
    expect(mode.index, 0);
    expect(mode.total, 3);
    expect(mode.remaining, const Duration(minutes: 10));
    expect(mode.timeBudget, const Duration(minutes: 35));
    expect(mode.warnAt, const Duration(seconds: 300));
    expect(mode.answered, {0, 1});
    expect(mode.marked, {0});
  });

  testWidgets('MCK-01: the module view offers the reference sheet', (
    tester,
  ) async {
    await _pump(tester, _cubit(_module()));
    expect(find.text(MockCopy.reference), findsOneWidget);
    expect(_view(tester).examBarTrailing, isNotNull);
  });

  testWidgets('MCK-01: an SPR question maps the typed text', (tester) async {
    await _pump(tester, _cubit(_module(index: 1)));
    final view = _view(tester);
    expect(view.question.kind, isA<SprKind>());
    expect(view.question.label, 'Question 2');
    expect(view.answer.selected, isNull);
    expect(view.answer.sprText, '3/4');
    expect(view.answer.eliminated, isEmpty);
  });

  testWidgets('MCK-01: question view callbacks call the cubit', (
    tester,
  ) async {
    final cubit = _cubit(_module());
    await _pump(tester, cubit);
    final view = _view(tester);
    view.onSelect!('A');
    view.onSprChanged!('12');
    view.onMark!();
    view.onEliminate!('D');
    view.onRestore!('C');
    view.onJumpTo!(2);
    view.onNext!();
    view.onPrev!();
    view.onToggleTimer!();
    view.onReview!();
    verify(() => cubit.select('A')).called(1);
    verify(() => cubit.sprChanged('12')).called(1);
    verify(cubit.toggleMark).called(1);
    verify(() => cubit.toggleEliminate('D')).called(1);
    verify(() => cubit.toggleEliminate('C')).called(1);
    verify(() => cubit.goTo(2)).called(1);
    verify(cubit.next).called(1);
    verify(cubit.prev).called(1);
    verify(cubit.toggleTimer).called(1);
    verify(cubit.openReview).called(1);
  });

  testWidgets('MCK-01: callbacks are disabled while submitting', (
    tester,
  ) async {
    await _pump(tester, _cubit(_module(submitting: true)));
    final view = _view(tester);
    expect(view.onSelect, isNull);
    expect(view.onSprChanged, isNull);
    expect(view.onMark, isNull);
    expect(view.onEliminate, isNull);
    expect(view.onRestore, isNull);
    expect(view.onJumpTo, isNull);
    expect(view.onNext, isNull);
    expect(view.onPrev, isNull);
    expect(view.onReview, isNull);
    expect(
      tester
          .widgetList<AbsorbPointer>(
            find.descendant(
              of: find.byType(QuestionView),
              matching: find.byType(AbsorbPointer),
            ),
          )
          .any((w) => w.absorbing),
      isTrue,
    );
    expect(find.text(MockCopy.submitting), findsOneWidget);
  });

  for (final reviewOpen in [false, true]) {
    testWidgets(
      'MCK-01: Leave works while submitting '
      '(${reviewOpen ? 'review' : 'module'})',
      (tester) async {
        final router = await _pump(
          tester,
          _cubit(_module(submitting: true, reviewOpen: reviewOpen)),
        );
        await tester.tap(find.text(MockCopy.leaveButton));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(router.state.matchedLocation, '/mock-exams');
      },
    );
  }

  testWidgets('MCK-01: back goes to the mock hub', (tester) async {
    final router = await _pump(tester, _cubit(_module()));
    _view(tester).onBack!();
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/mock-exams');
  });

  testWidgets('MCK-01: a save error shows the not-saved banner', (
    tester,
  ) async {
    await _pump(
      tester,
      _cubit(_module(saveError: const AppError(ErrorCodes.network))),
    );
    expect(find.text(MockCopy.notSaved), findsOneWidget);
    expect(find.text(MockCopy.saveStopped), findsNothing);
  });

  testWidgets('MCK-01: an invalid-input save error says saving stopped', (
    tester,
  ) async {
    await _pump(
      tester,
      _cubit(_module(saveError: const AppError(ErrorCodes.invalidInput))),
    );
    expect(find.text(MockCopy.saveStopped), findsOneWidget);
  });

  testWidgets('MCK-01: a submit error offers retry that submits again', (
    tester,
  ) async {
    final cubit = _cubit(
      _module(submitError: const AppError(ErrorCodes.network)),
    );
    await _pump(tester, cubit);
    expect(find.text(MockCopy.submitError), findsOneWidget);
    await tester.tap(find.text(MockCopy.retrySubmit));
    await tester.pump();
    verify(cubit.submitModule).called(1);
  });

  for (final width in [360.0, 1280.0]) {
    testWidgets('MCK-01: review with time up and a submit error offers retry '
        'at ${width.toInt()}', (tester) async {
      final state = _module(
        reviewOpen: true,
        submitError: const AppError(ErrorCodes.network),
      ).copyWith(remaining: Duration.zero);
      final cubit = _cubit(state);
      await _pump(tester, cubit, width: width);
      expect(find.text(MockCopy.submitError), findsOneWidget);
      await tester.tap(find.text(MockCopy.retrySubmit));
      await tester.pump();
      verify(cubit.submitModule).called(1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('MCK-01: review shows the not-saved banner at '
        '${width.toInt()}', (tester) async {
      await _pump(
        tester,
        _cubit(
          _module(
            reviewOpen: true,
            saveError: const AppError(ErrorCodes.network),
          ),
        ),
        width: width,
      );
      expect(find.text(MockCopy.notSaved), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('MCK-01: no banners on a clean module', (tester) async {
    await _pump(tester, _cubit(_module()));
    expect(find.text(MockCopy.notSaved), findsNothing);
    expect(find.text(MockCopy.submitError), findsNothing);
    expect(find.text(MockCopy.submitting), findsNothing);
  });

  testWidgets('MCK-01: an open review replaces the question view', (
    tester,
  ) async {
    final stream = StreamController<MockExamState>();
    addTearDown(stream.close);
    final cubit = _cubit(_module(), stream: stream.stream);
    await _pump(tester, cubit);
    stream.add(_module(reviewOpen: true));
    await tester.pump();
    await tester.pump();
    expect(find.byType(QuestionView), findsNothing);
    expect(find.text(MockCopy.reviewTitle(1)), findsOneWidget);
  });

  testWidgets('MCK-01: gap and finished states render their titles', (
    tester,
  ) async {
    final stream = StreamController<MockExamState>();
    addTearDown(stream.close);
    final cubit = _cubit(
      MockExamGap(
        groupId: fakeGroupId,
        gapUntil: _serverNow,
        remaining: const Duration(minutes: 10),
      ),
      stream: stream.stream,
    );
    await _pump(tester, cubit);
    expect(find.text(MockCopy.gapTitle(1)), findsOneWidget);
    stream.add(const MockExamFinished(resultId: 'r1', result: fakeResult));
    await tester.pump();
    await tester.pump();
    expect(find.text(MockCopy.reportTitle(null)), findsOneWidget);
    expect(find.text(MockCopy.backToHub), findsOneWidget);
  });

  testWidgets(
    'MCK-04: the report cubit is created only when the result is shown',
    (tester) async {
      final stream = StreamController<MockExamState>();
      addTearDown(stream.close);
      final exam = _cubit(_module(), stream: stream.stream);
      final report = fakeReportCubit(const MockReportLoading());
      final reportGroups = <String>[];
      getIt
        ..registerFactoryParam<MockExamCubit, String, void>((_, _) => exam)
        ..registerFactoryParam<MockReportCubit, String, void>((groupId, _) {
          reportGroups.add(groupId);
          return report;
        });
      addTearDown(() async {
        await getIt.unregister<MockExamCubit>();
        await getIt.unregister<MockReportCubit>();
      });
      await _pump(tester, exam, screen: true);
      expect(reportGroups, isEmpty);

      stream.add(
        MockExamGap(
          groupId: fakeGroupId,
          gapUntil: _serverNow,
          remaining: const Duration(minutes: 10),
        ),
      );
      await tester.pump();
      expect(reportGroups, isEmpty);

      stream.add(const MockExamFinished(resultId: 'r1'));
      await tester.pump();
      expect(reportGroups, isEmpty);

      stream.add(const MockExamFinished(resultId: 'r1', result: fakeResult));
      await tester.pump();
      await tester.pump();
      expect(reportGroups, [fakeGroupId]);
      verify(report.load).called(1);
    },
  );

  group('MCK-01: leave confirmation', () {
    testWidgets('MCK-01: the phone exam bar fits Leave beside its tools', (
      tester,
    ) async {
      await _pump(tester, _cubit(_module()), width: 360);

      expect(find.byTooltip(MockCopy.leaveButton), findsOneWidget);
      expect(find.byTooltip(MockCopy.reference), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    Future<Future<bool> Function()> pumpScreen(
      WidgetTester tester,
      MockExamState state,
    ) async {
      final cubit = _cubit(state);
      getIt.registerFactoryParam<MockExamCubit, String, void>(
        (_, _) => cubit,
      );
      addTearDown(() => getIt.unregister<MockExamCubit>());
      Future<bool> Function()? confirm;
      await _pump(
        tester,
        cubit,
        screen: true,
        onConfirmLeave: (c) => confirm = c,
      );
      return confirm!;
    }

    testWidgets('MCK-01: a running module asks; Keep going stays', (
      tester,
    ) async {
      final confirm = await pumpScreen(tester, _module());
      final result = confirm();
      await tester.pumpAndSettle();
      expect(find.text(MockCopy.leaveTitle), findsOneWidget);
      expect(find.text(LearningCopy.leaveSavedBody), findsOneWidget);
      await tester.tap(find.text(MockCopy.keepGoing));
      await tester.pumpAndSettle();
      expect(await result, isFalse);
    });

    testWidgets('MCK-01: a running module asks; Leave leaves', (tester) async {
      final confirm = await pumpScreen(tester, _module());
      final result = confirm();
      await tester.pumpAndSettle();
      await tester.tap(find.text(MockCopy.leaveButton).last);
      await tester.pumpAndSettle();
      expect(await result, isTrue);
    });

    for (final (name, state) in <(String, MockExamState)>[
      ('submitting', _module(submitting: true)),
      ('finished', const MockExamFinished(resultId: 'r1')),
      ('failed', const MockExamFailed(AppError(ErrorCodes.network))),
    ]) {
      testWidgets('MCK-01: $name leaves without asking', (tester) async {
        final confirm = await pumpScreen(tester, state);
        final result = confirm();
        await tester.pump();
        expect(find.text(MockCopy.leaveTitle), findsNothing);
        expect(await result, isTrue);
      });
    }
  });
}
