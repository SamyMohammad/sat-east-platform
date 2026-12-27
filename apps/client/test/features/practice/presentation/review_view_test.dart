import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/practice/domain/entities/practice.dart';
import 'package:sat_east_client/features/practice/presentation/cubit/practice_cubit.dart';
import 'package:sat_east_client/features/practice/presentation/cubit/practice_state.dart';
import 'package:sat_east_client/features/practice/presentation/screens/review_screen.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view_mode.dart';
import 'package:sat_east_client/shared/widgets/question_view/rep_outcome.dart';

class _MockCubit extends MockCubit<PracticeState> implements PracticeCubit {}

PracticeQuestion _q(String id) => PracticeQuestion(
  id: id,
  kind: PracticeKind.mcq,
  difficulty: 'E',
  stemMd: 'Solve $id.',
  choices: const [PracticeChoice('A', 'One'), PracticeChoice('B', 'Two')],
);

PracticeInProgress _progress({int index = 1}) => PracticeInProgress(
  set: PracticeSet(
    attemptId: 'a1',
    repTarget: 4,
    questions: [_q('r1'), _q('r2'), _q('r3'), _q('r4')],
    answered: const {'r1'},
  ),
  index: index,
  outcomes: const [RepOutcome.answeredEarlier, null, null, null],
);

_MockCubit _cubit(PracticeState state) {
  final cubit = _MockCubit();
  whenListen(cubit, const Stream<PracticeState>.empty(), initialState: state);
  when(() => cubit.start(any())).thenAnswer((_) async {});
  when(() => cubit.startReview(any())).thenAnswer((_) async {});
  when(cubit.close).thenAnswer((_) async {});
  return cubit;
}

Future<GoRouter> _pump(
  WidgetTester tester,
  _MockCubit cubit, {
  Size size = const Size(360, 800),
  double textScale = 1,
  String? title,
  bool screen = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/review',
    routes: [
      GoRoute(
        path: '/courses',
        builder: (_, _) => const Scaffold(body: Text('Course map')),
      ),
      GoRoute(
        path: '/courses/topics/topic-1',
        builder: (_, _) => const Scaffold(body: Text('Topic destination')),
      ),
      GoRoute(
        path: '/review',
        builder: (_, _) => Scaffold(
          body: screen
              ? ReviewScreen(topicId: 'topic-1', title: title)
              : BlocProvider<PracticeCubit>.value(
                  value: cubit,
                  child: ReviewView(topicId: 'topic-1', title: title),
                ),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(
      theme: AppTheme.light(),
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return router;
}

String _path(GoRouter router) => router.routeInformationProvider.value.uri.path;

void main() {
  testWidgets('LRN-04: the screen starts the review, not practice', (
    tester,
  ) async {
    final cubit = _cubit(_progress());
    getIt.registerFactory<PracticeCubit>(() => cubit);
    addTearDown(() => getIt.unregister<PracticeCubit>());

    await _pump(tester, cubit, screen: true);

    verify(() => cubit.startReview('topic-1')).called(1);
    verifyNever(() => cubit.start(any()));
    await tester.pumpWidget(const SizedBox.shrink());
    verify(cubit.close).called(1);
  });

  testWidgets('LRN-04: loading shows a skeleton', (tester) async {
    await _pump(tester, _cubit(const PracticeLoading()));

    expect(find.byType(AppSkeleton), findsOneWidget);
  });

  testWidgets('LRN-04: a resumed review shows the question and its slots', (
    tester,
  ) async {
    await _pump(tester, _cubit(_progress()));

    expect(find.text('Solve r2.'), findsOneWidget);
    expect(find.text('Question 2 of 4'), findsOneWidget);
    expect(find.textContaining('Quiz unlocks'), findsNothing);
    final mode =
        tester.widget<QuestionView>(find.byType(QuestionView)).mode
            as PracticeMode;
    expect(mode.outcomes.first, RepOutcome.answeredEarlier);
    expect(mode.modeLabel, 'Review');
    // Same bar as practice: a close button and the rep count.
    expect(find.byIcon(AppIcons.close), findsOneWidget);
    expect(find.text('2 / 4'), findsOneWidget);
  });

  testWidgets('LRN-04: the topic title is the review title when given', (
    tester,
  ) async {
    await _pump(tester, _cubit(_progress()), title: 'Linear equations');

    expect(
      tester.widget<QuestionView>(find.byType(QuestionView)).title,
      'Linear equations',
    );
  });

  testWidgets('LRN-04: back from a question goes to the topic', (tester) async {
    final router = await _pump(tester, _cubit(_progress()));

    await tester.tap(find.byTooltip('Back to topic'));
    await tester.pumpAndSettle();

    expect(_path(router), '/courses/topics/topic-1');
  });

  testWidgets('LRN-04: summary after a resume has no score and one button', (
    tester,
  ) async {
    final router = await _pump(
      tester,
      _cubit(const PracticeSummary(correctFirstTry: 1, total: 4)),
    );

    expect(find.text('Review complete'), findsOneWidget);
    expect(find.text('You answered all 4 questions.'), findsOneWidget);
    expect(
      find.text('The topic page shows when you can retake the quiz.'),
      findsOneWidget,
    );
    expect(find.textContaining('first try'), findsNothing);
    expect(find.textContaining('/'), findsNothing);
    expect(find.byType(FilledButton), findsOneWidget);
    await tester.tap(find.text('Back to topic'));
    await tester.pumpAndSettle();
    expect(_path(router), '/courses/topics/topic-1');
  });

  for (final (code, message) in <(String, String)>[
    (ErrorCodes.invalidInput, 'Nothing left to review.'),
    (ErrorCodes.poolExhausted, 'No review questions yet. Ask your teacher.'),
    (
      ErrorCodes.topicLocked,
      'This topic is locked. Pass the previous quiz first.',
    ),
    (ErrorCodes.notEnrolled, "You're not enrolled in a course yet."),
    (
      ErrorCodes.accessExpired,
      'Your access has ended. Your progress is saved. Contact your teacher.',
    ),
  ]) {
    testWidgets('LRN-04: $code shows its copy and goes back to the topic', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        _cubit(PracticeFailed(AppError(code))),
      );

      expect(find.text(message), findsOneWidget);
      await tester.tap(find.text('Back to topic'));
      await tester.pumpAndSettle();
      expect(_path(router), '/courses/topics/topic-1');
    });
  }

  testWidgets('LRN-04: retry restarts the review', (tester) async {
    final cubit = _cubit(const PracticeFailed(AppError(ErrorCodes.network)));

    await _pump(tester, cubit);
    expect(find.text('Check your connection and try again.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();

    verify(() => cubit.startReview('topic-1')).called(1);
    verifyNever(() => cubit.start(any()));
  });

  testWidgets('LRN-04: secondary action on a failure goes to the topic', (
    tester,
  ) async {
    final router = await _pump(
      tester,
      _cubit(const PracticeFailed(AppError(ErrorCodes.internal))),
    );

    await tester.tap(find.text('Back to topic'));
    await tester.pumpAndSettle();

    expect(_path(router), '/courses/topics/topic-1');
  });

  for (final width in [360.0, 1280.0]) {
    for (final (name, state) in <(String, PracticeState)>[
      ('question', _progress()),
      ('summary', const PracticeSummary(correctFirstTry: 0, total: 10)),
      (
        'failure',
        const PracticeFailed(AppError(ErrorCodes.poolExhausted)),
      ),
    ]) {
      testWidgets('LRN-04: review $name fits $width at 2x text', (
        tester,
      ) async {
        await _pump(
          tester,
          _cubit(state),
          size: Size(width, 800),
          textScale: 2,
        );

        expect(tester.takeException(), isNull);
      });
    }
  }
}
