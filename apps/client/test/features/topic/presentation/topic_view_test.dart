import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_hues.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/quiz/presentation/quiz_entry.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_link.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';
import 'package:sat_east_client/features/topic/domain/repositories/topic_repository.dart';
import 'package:sat_east_client/features/topic/presentation/cubit/topic_cubit.dart';
import 'package:sat_east_client/features/topic/presentation/cubit/topic_state.dart';
import 'package:sat_east_client/features/topic/presentation/screens/topic_screen.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/focus_ring.dart';
import 'package:sat_east_client/shared/widgets/icon_tile.dart';

import '../topic_page_helpers.dart';

class _Cubit extends MockCubit<TopicState> implements TopicCubit {}

class _Repository extends Mock implements TopicRepository {}

/// A [TopicView] on a real cubit whose clock the test moves.
Future<TopicCubit> _pumpLive(
  WidgetTester tester,
  _Repository repository,
  DateTime Function() now,
) async {
  final cubit = TopicCubit(repository, now: now);
  addTearDown(cubit.close);
  await cubit.load('t1');
  final router = GoRouter(
    initialLocation: '/courses/topics/t1',
    routes: [
      GoRoute(
        path: '/courses/topics/t1',
        builder: (_, _) => Scaffold(
          body: BlocProvider<TopicCubit>.value(
            value: cubit,
            child: const TopicView(topicId: 't1'),
          ),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
  );
  await tester.pump();
  return cubit;
}

Future<void> _lifecycle(
  WidgetTester tester,
  List<AppLifecycleState> states,
) async {
  states.forEach(tester.binding.handleAppLifecycleStateChanged);
  await tester.pump();
}

TopicLoaded _loaded(QuizStatus quiz, {int practice = 4, TopicLink? next}) =>
    TopicLoaded(
      TopicDetail(
        id: 't1',
        title: 'Linear equations',
        sortLabel: '1.1',
        status: TopicStatus.open,
        practiceCount: practice,
        practiceMin: 10,
        quiz: quiz,
        nextTopic: next,
        passMark: 75,
      ),
    );

Future<(_Cubit, GoRouter)> _pump(
  WidgetTester tester,
  TopicState state, {
  double width = 360,
  double scale = 1,
  double height = 800,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final cubit = _Cubit();
  whenListen(cubit, const Stream<TopicState>.empty(), initialState: state);
  when(() => cubit.load(any())).thenAnswer((_) async {});
  final router = GoRouter(
    initialLocation: '/courses/topics/t1',
    routes: [
      GoRoute(
        path: '/courses/topics/t1',
        builder: (_, _) => Scaffold(
          body: BlocProvider<TopicCubit>.value(
            value: cubit,
            child: const TopicView(topicId: 't1'),
          ),
        ),
      ),
      GoRoute(
        path: '/courses/topics/t1/video/v1',
        builder: (_, _) => const Scaffold(body: Text('Video destination')),
      ),
      GoRoute(
        path: '/courses/topics/t1/practice',
        builder: (_, _) => const Scaffold(body: Text('Practice destination')),
      ),
      GoRoute(
        path: '/courses/topics/t1/review',
        builder: (_, _) => const Scaffold(body: Text('Review destination')),
      ),
      GoRoute(
        path: '/courses/topics/t1/quiz',
        builder: (_, _) => const Scaffold(body: Text('Quiz destination')),
      ),
      GoRoute(
        path: '/courses/topics/t2',
        builder: (_, _) => const Scaffold(body: Text('Next topic destination')),
      ),
      GoRoute(
        path: '/courses',
        builder: (_, _) => const Scaffold(body: Text('Course destination')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(
      theme: AppTheme.light(),
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return (cubit, router);
}

Finder _button(String text) => find.ancestor(
  of: find.text(text),
  matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
);

void main() {
  testWidgets('PRC-03: finished practice stays a compact touch target', (
    tester,
  ) async {
    await _pump(tester, _loaded(const QuizAvailable(), practice: 10));
    final row = find
        .ancestor(
          of: find.text('Practice'),
          matching: find.byType(FocusRing),
        )
        .first;
    expect(tester.getSize(row).height, 48);
  });

  testWidgets('PRC-03: first load reveals the full current quiz card', (
    tester,
  ) async {
    const height = 340.0;
    await _pump(
      tester,
      TopicLoaded(buildTopic()),
      height: height,
    );
    final button = _button('Start quiz').first;
    expect(tester.getTopLeft(find.text('Quiz')).dy, greaterThanOrEqualTo(0));
    expect(tester.getBottomRight(button).dy, lessThanOrEqualTo(height));
  });

  testWidgets('PRC-03: a current card taller than the page keeps its button', (
    tester,
  ) async {
    const height = 420.0;
    await _pump(
      tester,
      TopicLoaded(
        buildTopic(
          videos: [
            for (var i = 1; i <= 8; i++) testVideo(i, pct: 0, done: false),
          ],
          videoDone: false,
        ),
      ),
      height: height,
    );
    await tester.pumpAndSettle();
    final button = loadingButton('Watch video');
    expect(tester.getTopLeft(button).dy, greaterThanOrEqualTo(0));
    expect(tester.getBottomRight(button).dy, lessThanOrEqualTo(height));
  });

  testWidgets('PRC-03: an unfocused visible page keeps its cooldown reload', (
    tester,
  ) async {
    final repository = _Repository();
    var now = DateTime.utc(2026, 12, 27, 12);
    final cooldown = QuizCooldown(
      availableAt: now.add(const Duration(minutes: 1)),
    );
    when(() => repository.getTopic('t1')).thenAnswer(
      (_) async => Success(_loaded(cooldown, practice: 10).topic),
    );
    final cubit = await _pumpLive(tester, repository, () => now);
    verify(() => repository.getTopic('t1')).called(1);

    await _lifecycle(tester, [AppLifecycleState.inactive]);
    now = now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(minutes: 1));
    verify(() => repository.getTopic('t1')).called(1);
    await _lifecycle(tester, [AppLifecycleState.resumed]);
    // Going off screen cancels the retry. Closing the cubit here would leave
    // the teardown waiting on a future of the finished fake clock.
    cubit.setAppActive(active: false, hidden: true);
  });

  testWidgets('PRC-03: a hidden page waits for the window to show again', (
    tester,
  ) async {
    final repository = _Repository();
    var now = DateTime.utc(2026, 12, 27, 12);
    final cooldown = QuizCooldown(
      availableAt: now.add(const Duration(minutes: 1)),
    );
    when(() => repository.getTopic('t1')).thenAnswer(
      (_) async => Success(_loaded(cooldown, practice: 10).topic),
    );
    final cubit = await _pumpLive(tester, repository, () => now);
    verify(() => repository.getTopic('t1')).called(1);

    await _lifecycle(tester, [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ]);
    now = now.add(const Duration(minutes: 2));
    await tester.pump(const Duration(minutes: 2));
    verifyNever(() => repository.getTopic('t1'));
    // Shown again without focus: the overdue reload is waiting.
    await _lifecycle(tester, [AppLifecycleState.inactive]);
    now = now.add(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 30));
    verify(() => repository.getTopic('t1')).called(1);
    await _lifecycle(tester, [AppLifecycleState.resumed]);
    // Going off screen cancels the retry. Closing the cubit here would leave
    // the teardown waiting on a future of the finished fake clock.
    cubit.setAppActive(active: false, hidden: true);
  });

  testWidgets('PRC-03: coming back to the app reloads the topic once', (
    tester,
  ) async {
    final repository = _Repository();
    var now = DateTime.utc(2026, 12, 27, 12);
    when(() => repository.getTopic('t1')).thenAnswer(
      (_) async => Success(_loaded(const QuizAvailable()).topic),
    );
    await _pumpLive(tester, repository, () => now);
    verify(() => repository.getTopic('t1')).called(1);

    await _lifecycle(tester, [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ]);
    now = now.add(const Duration(minutes: 5));
    await _lifecycle(tester, [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);

    verify(() => repository.getTopic('t1')).called(1);
  });

  testWidgets('topic_step_rows_have_distinct_hues_at_360_text2x', (
    tester,
  ) async {
    await _pump(tester, _loaded(const QuizAvailable()), scale: 2);
    final tiles = tester.widgetList<IconTile>(find.byType(IconTile)).toList();
    expect(tiles.map((tile) => tile.hue), [SubjectHue.violet, SubjectHue.rose]);
    expect(
      find.ancestor(
        of: find.byType(IconTile).first,
        matching: find.byType(Row),
      ),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('LRN-02: video return reloads the retained topic once', (
    tester,
  ) async {
    final (cubit, router) = await _pump(
      tester,
      const TopicLoaded(
        TopicDetail(
          id: 't1',
          title: 'Topic',
          sortLabel: '1',
          status: TopicStatus.open,
          practiceCount: 0,
          practiceMin: 10,
          quiz: QuizAvailable(),
          videoDone: false,
          videos: [
            TopicVideo(
              assetId: 'v1',
              title: 'Lesson',
              durationS: 600,
              provider: VideoProvider.r2Hls,
              pct: 40,
              lastPositionS: 120,
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Lesson'));
    await tester.pumpAndSettle();
    expect(find.text('Video destination'), findsOneWidget);
    verifyNever(() => cubit.load('t1'));
    router.pop();
    await tester.pumpAndSettle();
    verify(() => cubit.load('t1')).called(1);
  });
  testWidgets('PRC-03: screen starts one cubit and closes it on removal', (
    tester,
  ) async {
    final cubit = _Cubit();
    whenListen(
      cubit,
      const Stream<TopicState>.empty(),
      initialState: const TopicLoading(),
    );
    when(() => cubit.load(any())).thenAnswer((_) async {});
    when(cubit.close).thenAnswer((_) async {});
    var created = 0;
    getIt.registerFactory<TopicCubit>(() {
      created++;
      return cubit;
    });
    addTearDown(() => getIt.unregister<TopicCubit>());
    final router = GoRouter(
      initialLocation: '/courses/topics/t1',
      routes: [
        GoRoute(
          path: '/courses/topics/t1',
          builder: (_, _) => const Scaffold(body: TopicScreen(topicId: 't1')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    );
    await tester.pump();
    expect(created, 1);
    verify(() => cubit.load('t1')).called(1);
    await tester.pumpWidget(const SizedBox.shrink());
    verify(cubit.close).called(1);
  });

  testWidgets('PRC-03: loading renders skeleton', (tester) async {
    await _pump(tester, const TopicLoading());
    expect(find.byType(AppSkeleton), findsOneWidget);
  });

  for (final width in [360.0, 1280.0]) {
    for (final (name, quiz) in <(String, QuizStatus)>[
      ('available', const QuizAvailable()),
      ('in progress', const QuizInProgress(attemptId: 'a1')),
      ('practice needed', const QuizPracticeNeeded(count: 4, min: 10)),
      (
        'cooldown',
        QuizCooldown(availableAt: DateTime.utc(2026, 10, 18, 12, 30)),
      ),
      ('review needed', const QuizReviewNeeded()),
    ]) {
      testWidgets('PRC-03: $name fits $width', (tester) async {
        await _pump(tester, _loaded(quiz), width: width);
        expect(find.textContaining('Linear equations'), findsWidgets);
        expect(find.text('4 of 10 questions answered'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('LRN-01: review needed explains and disables the quiz', (
    tester,
  ) async {
    await _pump(tester, _loaded(const QuizReviewNeeded()));
    expect(
      find.text('Review your missed skills before retaking the quiz.'),
      findsOneWidget,
    );
    // A waiting quiz offers no start button; the lock line says why.
    expect(_button('Start quiz'), findsNothing);
  });

  for (final (quiz, label) in <(QuizStatus, String)>[
    (const QuizReviewNeeded(), 'Start review'),
    (
      const QuizReviewNeeded(started: true, answered: 2, total: 4),
      'Continue review',
    ),
  ]) {
    testWidgets('LRN-04: $label opens the review with the topic title', (
      tester,
    ) async {
      await _pump(tester, _loaded(quiz, practice: 10));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text('Review destination'), findsOneWidget);
      expect(
        GoRouterState.of(tester.element(find.text('Review destination'))).extra,
        'Linear equations',
      );
    });
  }

  for (final (quiz, label) in <(QuizStatus, String)>[
    (const QuizAvailable(), 'Start quiz'),
    (const QuizInProgress(attemptId: 'a1'), 'Resume quiz'),
  ]) {
    testWidgets('PRC-03: $label navigates to quiz', (tester) async {
      await _pump(tester, _loaded(quiz, practice: 10));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text('Quiz destination'), findsOneWidget);
      expect(
        GoRouterState.of(tester.element(find.text('Quiz destination'))).extra,
        QuizEntry.startOrResume,
      );
    });
  }

  testWidgets('PRC-03: practice button navigates to practice', (tester) async {
    await _pump(tester, _loaded(const QuizAvailable()));
    await tester.tap(_button('Continue practice'));
    await tester.pumpAndSettle();
    expect(find.text('Practice destination'), findsOneWidget);
  });

  testWidgets('PRC-03: practice gate disables quiz with exact remaining copy', (
    tester,
  ) async {
    await _pump(tester, _loaded(const QuizPracticeNeeded(count: 4, min: 10)));
    expect(
      find.text('Answer 6 more questions to finish this step.'),
      findsOneWidget,
    );
    expect(find.text('Finish practice first'), findsOneWidget);
    expect(_button('Start quiz'), findsNothing);
  });

  testWidgets('PRC-03: cooldown uses localized local date and time', (
    tester,
  ) async {
    final local = DateTime.utc(2026, 10, 18, 12, 30).toLocal();
    await _pump(
      tester,
      _loaded(QuizCooldown(availableAt: local), practice: 10),
    );
    final context = tester.element(find.byType(TopicView));
    final l10n = MaterialLocalizations.of(context);
    final date = l10n.formatMediumDate(local);
    final time = l10n.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final value = '$date $time';
    expect(find.text('You can retake the quiz after $value.'), findsOneWidget);
    expect(_button('Start quiz'), findsNothing);
  });

  testWidgets('PRC-03: prior pass and best score stay visible on retake', (
    tester,
  ) async {
    await _pump(
      tester,
      _loaded(
        const QuizAvailable(bestScorePct: 83.33, passed: true),
        practice: 10,
      ),
    );
    expect(find.text('Topic passed'), findsOneWidget);
    expect(find.text('Best score 83%'), findsWidgets);
    await tester.tap(find.text('Best score 83%').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<ButtonStyleButton>(_button('Retake quiz')).onPressed,
      isNotNull,
    );
  });

  testWidgets('LRN-02: Go to next topic opens it with its title', (
    tester,
  ) async {
    await _pump(
      tester,
      _loaded(
        const QuizAvailable(bestScorePct: 100, passed: true),
        practice: 10,
        next: const TopicLink(
          id: 't2',
          title: 'Systems of equations',
          sortLabel: '1.2',
        ),
      ),
    );
    await tester.tap(find.text('Go to next topic'));
    await tester.pumpAndSettle();
    expect(find.text('Next topic destination'), findsOneWidget);
    expect(
      GoRouterState.of(
        tester.element(find.text('Next topic destination')),
      ).extra,
      'Systems of equations',
    );
  });

  testWidgets('LRN-02: Back to course goes to the course map', (tester) async {
    await _pump(
      tester,
      _loaded(
        const QuizAvailable(bestScorePct: 100, passed: true),
        practice: 10,
      ),
    );
    await tester.tap(find.text('Back to course'));
    await tester.pumpAndSettle();
    expect(find.text('Course destination'), findsOneWidget);
  });

  for (final (code, copy) in [
    (
      ErrorCodes.topicLocked,
      'This topic is locked. Pass the previous quiz first.',
    ),
    (
      ErrorCodes.accessExpired,
      'Your access has ended. Your progress is saved. Contact your teacher.',
    ),
    (ErrorCodes.notEnrolled, "You're not enrolled in a course yet."),
    (ErrorCodes.network, 'Check your connection and try again.'),
    (ErrorCodes.internal, 'Something went wrong. Try again.'),
  ]) {
    testWidgets('PRC-03: $code uses safe shared error copy', (tester) async {
      await _pump(
        tester,
        TopicFailed(AppError(code, 'secret database detail')),
      );
      expect(find.text(copy), findsOneWidget);
      expect(find.textContaining('secret database detail'), findsNothing);
    });
  }

  testWidgets('PRC-03: retry reloads current topic', (tester) async {
    final (cubit, _) = await _pump(
      tester,
      const TopicFailed(AppError(ErrorCodes.network)),
    );
    await tester.tap(find.text('Retry'));
    verify(() => cubit.load('t1')).called(1);
  });
}
