import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/router/student_page.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/course_map/presentation/course_map_copy.dart';
import 'package:sat_east_client/features/course_map/presentation/course_map_marks.dart';
import 'package:sat_east_client/features/course_map/presentation/cubit/course_map_cubit.dart';
import 'package:sat_east_client/features/course_map/presentation/cubit/course_map_state.dart';
import 'package:sat_east_client/features/course_map/presentation/screens/course_map_screen.dart';
import 'package:sat_east_client/features/course_map/presentation/widgets/current_topic_card.dart';
import 'package:sat_east_client/features/course_map/presentation/widgets/topic_row.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/path_rail.dart';

import '../course_map_fixtures.dart';

Future<void> _pump(
  WidgetTester tester,
  CourseMapState state, {
  Size size = const Size(360, 800),
  FakeCourseMapCubit? cubit,
  bool reduced = false,
  bool accessApp = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final c = cubit ?? courseMapCubit(state);
  final router = GoRouter(
    initialLocation: '/courses',
    routes: [
      GoRoute(
        path: '/catalogue',
        builder: (context, _) => const Scaffold(body: Text('catalogue page')),
      ),
      GoRoute(
        path: '/teacher',
        builder: (context, _) => const Scaffold(body: Text('teacher area')),
      ),
      GoRoute(
        path: '/activate',
        builder: (context, _) => const Scaffold(body: Text('activation form')),
      ),
      GoRoute(
        path: '/courses',
        builder: (context, _) => Scaffold(
          body: BlocProvider<CourseMapCubit>.value(
            value: c,
            child: CourseMapView(accessApp: accessApp),
          ),
        ),
        routes: [
          GoRoute(
            path: 'topics/:id',
            builder: (context, s) =>
                Scaffold(body: Text('topic:${s.pathParameters['id']}')),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(
      theme: AppTheme.light(),
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

const _passedNoScore = MapTopic(
  id: 't0',
  slug: 'expressions',
  title: 'Expressions',
  sortLabel: '1.0',
  isFreePreview: false,
  status: TopicStatus.completed,
  lockReason: null,
);
const _passedScored = MapTopic(
  id: 't1',
  slug: 'linear',
  title: 'Linear equations',
  sortLabel: '1.1',
  isFreePreview: false,
  status: TopicStatus.completed,
  lockReason: null,
  bestScorePct: 92,
);
const _twoUnits = [
  MapUnit(
    title: 'Algebra',
    topics: [_passedNoScore, _passedScored, openMapTopic],
  ),
  MapUnit(title: 'Advanced math', topics: [lockedMapTopic]),
];

void main() {
  testWidgets('LRN-01: the head continues to the numbered topic', (
    tester,
  ) async {
    await _pump(
      tester,
      CourseMapLoaded(courseMapFixture(continueTopic: continueMapTopic)),
    );
    final action = find.text('Continue: 1.2 Systems');
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.text('topic:t2'), findsOneWidget);
  });

  testWidgets('LRN-01: first load reveals a current card deep in the map', (
    tester,
  ) async {
    const height = 640.0;
    await _pump(
      tester,
      CourseMapLoaded(
        courseMapFixture(
          continueTopic: continueMapTopic,
          units: [
            for (var i = 0; i < 6; i++)
              MapUnit(
                title: 'Passed unit ${i + 1}',
                topics: const [completedMapTopic],
              ),
            const MapUnit(title: 'Current unit', topics: [openMapTopic]),
            for (var i = 0; i < 6; i++)
              MapUnit(
                title: 'Later unit ${i + 1}',
                topics: const [lockedMapTopic],
              ),
          ],
        ),
      ),
      size: const Size(360, height),
      reduced: true,
    );
    final viewport = tester.getRect(find.byType(Scrollable));
    final card = tester.getRect(find.byType(CurrentTopicCard));
    expect(
      card.top - viewport.top,
      moreOrLessEquals((viewport.height - card.height) / 3, epsilon: 2),
    );
    expect(find.text('Passed unit 1'), findsOneWidget);
  });

  testWidgets('LRN-01: a map loaded behind practice reveals when it shows', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cubit = courseMapCubit(
      CourseMapLoaded(
        courseMapFixture(
          continueTopic: continueMapTopic,
          units: [
            for (var i = 0; i < 8; i++)
              MapUnit(
                title: 'Passed unit ${i + 1}',
                topics: const [completedMapTopic],
              ),
            const MapUnit(title: 'Current unit', topics: [openMapTopic]),
          ],
        ),
      ),
    );
    late final GoRouter router;
    Widget page(GoRouterState state, Widget child) => StudentPage(
      router: router,
      pageKey: state.pageKey,
      blocked: () => false,
      child: child,
    );
    router = GoRouter(
      initialLocation: '/courses/topics/t2/practice',
      routes: [
        GoRoute(
          path: '/courses',
          builder: (context, s) => page(
            s,
            Scaffold(
              body: BlocProvider<CourseMapCubit>.value(
                value: cubit,
                child: const CourseMapView(accessApp: false),
              ),
            ),
          ),
          routes: [
            GoRoute(
              path: 'topics/:id/practice',
              builder: (context, s) =>
                  page(s, const Scaffold(body: Text('practice page'))),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    );
    await tester.pumpAndSettle();
    expect(find.text('practice page'), findsOneWidget);

    router.go('/courses');
    await tester.pumpAndSettle();

    final card = tester.getRect(find.byType(CurrentTopicCard));
    expect(card.top, greaterThanOrEqualTo(0));
    expect(card.bottom, lessThanOrEqualTo(640));
  });

  testWidgets(
    'LRN-01: refresh preserves the scroll position chosen by the student',
    (tester) async {
      final map = currentMapFixture();
      final initial = CourseMapLoaded(map);
      final cubit = courseMapCubit(initial);
      final states = StreamController<CourseMapState>();
      addTearDown(states.close);
      whenListen(cubit, states.stream, initialState: initial);
      await _pump(tester, initial, cubit: cubit, size: const Size(360, 420));
      final scroll = find.byType(Scrollable);
      final position = tester.state<ScrollableState>(scroll).position;
      expect(position.pixels, greaterThan(0));
      await tester.drag(scroll, const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(position.pixels, 0);
      states.add(CourseMapLoaded(map, step: const PracticeStep(6, 10)));
      await tester.pumpAndSettle();
      expect(position.pixels, 0);
    },
  );

  testWidgets('staff_preview: banner leads back to the teacher area', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    const draft = MapTopic(
      id: 'd1',
      slug: 'draft',
      title: 'Draft topic',
      sortLabel: '1.2',
      isFreePreview: false,
      status: TopicStatus.open,
      lockReason: null,
      isDraft: true,
    );
    await _pump(
      tester,
      const CourseMapLoaded(
        CourseMap(
          courseId: 'c1',
          slug: 'sat',
          title: 'SAT Math',
          continueTopic: null,
          access: CourseAccess.staff,
          units: [
            MapUnit(title: 'Algebra', topics: [openMapTopic, draft]),
          ],
        ),
      ),
    );
    expect(find.text(CourseMapCopy.staffBanner), findsOneWidget);
    expect(find.text(CourseMapCopy.previewBanner), findsNothing);
    expect(find.text(CourseMapCopy.draftChip), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('1.2 Draft topic, Open, Draft'), findsOne);
    handle.dispose();
    await tester.tap(find.text(CourseMapCopy.backToTeacher));
    await tester.pumpAndSettle();
    expect(find.text('teacher area'), findsOneWidget);
  });

  testWidgets('CRS-06: preview banner shows copy', (tester) async {
    await _pump(tester, CourseMapLoaded(previewMapFixture()));
    expect(
      find.text(
        CourseMapCopy.previewBanner,
      ),
      findsOneWidget,
    );
  });
  testWidgets('CRS-06: needs_access row links to activate', (tester) async {
    await _pump(tester, CourseMapLoaded(previewMapFixture()));
    await tester.tap(find.text('Activation needed').first);
    await tester.pumpAndSettle();
    expect(find.text('activation form'), findsOneWidget);
    expect(find.text('topic:paid'), findsNothing);
  });
  testWidgets('ACC-02: access app preview has no banner or activation', (
    tester,
  ) async {
    await _pump(
      tester,
      CourseMapLoaded(previewMapFixture()),
      accessApp: true,
    );
    expect(find.text(CourseMapCopy.previewBanner), findsNothing);
    expect(find.text('Enter activation code'), findsNothing);
    expect(find.text('Activation needed'), findsNothing);
    expect(find.text('Not available on this account'), findsWidgets);
  });
  testWidgets('ACC-02: access app locked-for-access row does not navigate', (
    tester,
  ) async {
    await _pump(
      tester,
      CourseMapLoaded(previewMapFixture()),
      accessApp: true,
    );
    await tester.tap(find.text('Not available on this account').first);
    await tester.pumpAndSettle();
    expect(find.text('activation form'), findsNothing);
    expect(find.text('topic:paid'), findsNothing);
  });
  testWidgets('ACC-02: access app not enrolled shows only the neutral text', (
    tester,
  ) async {
    await _pump(
      tester,
      const CourseMapFailed(AppError(ErrorCodes.notEnrolled)),
      accessApp: true,
    );
    expect(find.text('No active courses on this account'), findsOneWidget);
    expect(find.text('Enter activation code'), findsNothing);
    expect(find.text('Browse courses'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(TextButton), findsNothing);
  });
  testWidgets('CRS-06: preview with no free topic renders all locked', (
    tester,
  ) async {
    await _pump(tester, CourseMapLoaded(previewMapFixture(noFreeTopic: true)));
    expect(find.text('Activation needed'), findsNWidgets(2));
    expect(find.text('Open'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelled_unlock_does_not_acknowledge_new_refresh', (
    tester,
  ) async {
    var first = 0;
    var replacement = 0;
    Widget row({required bool active, required VoidCallback onComplete}) =>
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: TopicRow(
              topic: openMapTopic,
              mark: TopicMark.open,
              justUnlocked: active,
              onUnlockComplete: onComplete,
            ),
          ),
        );
    await tester.pumpWidget(row(active: true, onComplete: () => first++));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpWidget(
      row(active: false, onComplete: () => replacement++),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(first, 0);
    expect(replacement, 0);
    expect(find.byKey(const ValueKey('unlock-lock')), findsNothing);
  });

  testWidgets('LRN-01: discs follow the topic marks and show numbers', (
    tester,
  ) async {
    await _pump(
      tester,
      CourseMapLoaded(courseMapFixture(continueTopic: continueMapTopic)),
    );
    expect(
      tester
          .widgetList<PathRailDisc>(find.byType(PathRailDisc))
          .map((disc) => disc.state),
      [PathDiscState.passed, PathDiscState.current, PathDiscState.locked],
    );
    for (final number in ['1.1', '1.2']) {
      expect(
        find.descendant(
          of: find.byType(PathRailDisc),
          matching: find.text(number),
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets('LRN-01: an open topic that is not the continue topic is open', (
    tester,
  ) async {
    await _pump(tester, CourseMapLoaded(courseMapFixture()));
    expect(
      tester.widget<PathRailDisc>(find.byType(PathRailDisc).at(1)).state,
      PathDiscState.open,
    );
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Open topic'), findsNothing);
  });

  testWidgets('unlock_reduced_motion_shows_open_state', (tester) async {
    var acknowledged = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: TopicRow(
              topic: openMapTopic,
              mark: TopicMark.open,
              justUnlocked: true,
              onUnlockComplete: () => acknowledged++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Open'), findsOneWidget);
    expect(find.byKey(const ValueKey('unlock-lock')), findsNothing);
    expect(acknowledged, 1);
    expect(tester.binding.transientCallbackCount, 0);
  });
  testWidgets('unlock_acknowledges_after_signature_animation', (tester) async {
    var acknowledged = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: TopicRow(
            topic: openMapTopic,
            mark: TopicMark.open,
            justUnlocked: true,
            onUnlockComplete: () => acknowledged++,
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('unlock-lock')), findsOneWidget);
    expect(acknowledged, 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(acknowledged, 0);
    await tester.pump(const Duration(milliseconds: 251));
    await tester.pump();
    expect(find.byKey(const ValueKey('unlock-lock')), findsNothing);
    expect(acknowledged, 1);
  });
  for (final brightness in Brightness.values) {
    testWidgets('map_states_${brightness.name}_360_text2x', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: brightness == Brightness.light
              ? AppTheme.light()
              : AppTheme.dark(),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: SizedBox(
                width: 360,
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final (topic, mark) in [
                        (completedMapTopic, TopicMark.passed),
                        (openMapTopic, TopicMark.open),
                        (lockedMapTopic, TopicMark.locked),
                      ])
                        TopicRow(topic: topic, mark: mark),
                      const TopicRow(
                        topic: openMapTopic,
                        mark: TopicMark.current,
                        step: PracticeStep(6, 10),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Passed'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      expect(find.text('Locked'), findsOneWidget);
      expect(find.text('Practice · 6 of 10 done'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('PAY-01: unenrolled student can browse courses', (tester) async {
    await _pump(
      tester,
      const CourseMapFailed(AppError(ErrorCodes.notEnrolled)),
    );
    expect(find.text('Enter activation code'), findsOneWidget);
    await tester.tap(find.text('Browse courses'));
    await tester.pumpAndSettle();
    expect(find.text('catalogue page'), findsOneWidget);
  });
  for (final (name, size) in [
    ('360x800', const Size(360, 800)),
    ('1280x800', const Size(1280, 800)),
  ]) {
    testWidgets('L-1: loaded map renders without overflow at $name', (
      tester,
    ) async {
      await _pump(
        tester,
        CourseMapLoaded(courseMapFixture(continueTopic: continueMapTopic)),
        size: size,
      );
      expect(find.text('SAT Math'), findsOneWidget);
      expect(find.text('Algebra'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('L-1: loading shows the skeleton', (tester) async {
    await _pump(tester, const CourseMapLoading());
    expect(find.byType(AppSkeleton), findsOneWidget);
  });

  testWidgets('L-1: rows expose status in their semantics label', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, CourseMapLoaded(courseMapFixture()));
    // Units fade in once; their rows join semantics as the reveal ends.
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel('1.1 Linear equations, Passed, Free'),
      findsOne,
    );
    expect(find.bySemanticsLabel('1.2 Systems, Open'), findsOne);
    expect(
      find.bySemanticsLabel(
        '2.1 Quadratics, Locked, Pass the Systems quiz to open',
      ),
      findsOne,
    );
    handle.dispose();
  });

  testWidgets('L-1: row states show check, lock, free chip and lock line', (
    tester,
  ) async {
    await _pump(tester, CourseMapLoaded(courseMapFixture()));
    expect(find.byIcon(AppIcons.correct), findsOneWidget);
    // The locked disc and the locked status both show the lock.
    expect(find.byIcon(AppIcons.locked), findsNWidgets(2));
    expect(find.byIcon(AppIcons.next), findsNWidgets(2));
    expect(find.text('Free'), findsOneWidget);
    expect(find.text('Pass the Systems quiz to open'), findsOneWidget);
  });

  testWidgets('L-1: units without a title render no header', (tester) async {
    await _pump(
      tester,
      CourseMapLoaded(
        courseMapFixture(
          units: const [
            MapUnit(title: null, topics: [openMapTopic]),
          ],
        ),
      ),
    );
    expect(find.text('Systems'), findsOneWidget);
    expect(find.text('Algebra'), findsNothing);
  });

  testWidgets('L-1: tapping a locked row does not navigate', (tester) async {
    await _pump(tester, CourseMapLoaded(courseMapFixture()));
    await tester.tap(find.text('Quadratics'));
    await tester.pumpAndSettle();
    expect(find.text('topic:t3'), findsNothing);
    expect(find.text('SAT Math'), findsOneWidget);
  });

  testWidgets('L-1: tapping a completed row goes to its topic', (tester) async {
    await _pump(tester, CourseMapLoaded(courseMapFixture()));
    await tester.tap(find.text('Linear equations'));
    await tester.pumpAndSettle();
    expect(find.text('topic:t1'), findsOneWidget);
  });

  testWidgets('L-1: tapping an open row goes to its topic', (tester) async {
    await _pump(tester, CourseMapLoaded(courseMapFixture()));
    await tester.tap(find.text('Systems'));
    await tester.pumpAndSettle();
    expect(find.text('topic:t2'), findsOneWidget);
  });

  testWidgets('LRN-01: current topic card shows the step and continues', (
    tester,
  ) async {
    await _pump(
      tester,
      CourseMapLoaded(
        courseMapFixture(continueTopic: continueMapTopic),
        step: const PracticeStep(6, 10),
      ),
    );
    expect(find.text('In progress · step 3 of 5'), findsOneWidget);
    expect(find.text('Practice · 6 of 10 done'), findsOneWidget);
    final filled = [
      for (var i = 0; i < CurrentStep.total; i++)
        tester.widget<Container>(find.byKey(ValueKey('mini-step-$i'))),
    ].where((s) => (s.decoration! as BoxDecoration).color!.a == 1).length;
    expect(filled, 3);
    await tester.tap(find.text('Open topic'));
    await tester.pumpAndSettle();
    expect(find.text('topic:t2'), findsOneWidget);
  });

  testWidgets(
    'LRN-01: without a step the current card is a bare Open topic action',
    (tester) async {
      await _pump(
        tester,
        CourseMapLoaded(courseMapFixture(continueTopic: continueMapTopic)),
      );
      expect(find.text('In progress'), findsOneWidget);
      expect(find.textContaining('Practice'), findsNothing);
      expect(find.byKey(const ValueKey('mini-step-0')), findsNothing);
      await tester.tap(find.text('Open topic'));
      await tester.pumpAndSettle();
      expect(find.text('topic:t2'), findsOneWidget);
    },
  );

  testWidgets('LRN-01: a finished course shows no current card', (
    tester,
  ) async {
    await _pump(tester, CourseMapLoaded(courseMapFixture()));
    expect(find.text('Open topic'), findsNothing);
    expect(find.textContaining('In progress'), findsNothing);
  });

  testWidgets('LRN-01: head shows the course, method and X/Y passed', (
    tester,
  ) async {
    await _pump(tester, CourseMapLoaded(courseMapFixture(units: _twoUnits)));
    expect(find.text('SAT Math'), findsOneWidget);
    expect(find.text(CourseMapCopy.headSubtitle), findsOneWidget);
    expect(find.text('2/4'), findsOneWidget);
  });

  testWidgets('LRN-01: each unit shows its own X of Y topics passed', (
    tester,
  ) async {
    await _pump(tester, CourseMapLoaded(courseMapFixture(units: _twoUnits)));
    expect(find.text('2 of 3 topics passed'), findsOneWidget);
    expect(find.text('0 of 1 topics passed'), findsOneWidget);
  });

  testWidgets('LRN-01: passed shows the best score, or just Passed', (
    tester,
  ) async {
    await _pump(tester, CourseMapLoaded(courseMapFixture(units: _twoUnits)));
    expect(find.text('Passed · 92%'), findsOneWidget);
    expect(find.text('Passed'), findsOneWidget);
  });

  testWidgets('LRN-01: a lock reason names the quiz in the earlier unit', (
    tester,
  ) async {
    await _pump(tester, CourseMapLoaded(courseMapFixture(units: _twoUnits)));
    expect(find.text('Locked'), findsOneWidget);
    expect(find.text('Pass the Systems quiz to open'), findsOneWidget);
  });

  testWidgets('LRN-01: reduced motion shows filled progress at once', (
    tester,
  ) async {
    await _pump(
      tester,
      CourseMapLoaded(courseMapFixture(units: _twoUnits)),
      reduced: true,
    );
    expect(
      tester
          .widget<FractionallySizedBox>(
            find.byKey(const ValueKey('course-progress-fill')),
          )
          .widthFactor,
      .5,
    );
    expect(
      tester
          .widget<FractionallySizedBox>(
            find.byKey(const ValueKey('path-rail-fill')).first,
          )
          .heightFactor,
      2 / 3,
    );
  });

  for (final (width, wide) in [(360.0, false), (1280.0, true)]) {
    testWidgets('LRN-01: head layout at ${width.toInt()} (wide: $wide)', (
      tester,
    ) async {
      await _pump(
        tester,
        CourseMapLoaded(courseMapFixture(units: _twoUnits)),
        size: Size(width, 800),
      );
      final title = tester.widget<Text>(find.text('SAT Math'));
      expect(title.style?.fontSize, wide ? 40 : 32);
      final subtitle = tester.getRect(
        find.text(CourseMapCopy.headSubtitle),
      );
      final count = tester.getRect(find.text('2/4'));
      // Wide: progress sits beside the heading; narrow: below it.
      expect(count.top < subtitle.bottom, wide);
      expect(count.left > subtitle.right, wide);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('L-1: a course with no units shows the empty state', (
    tester,
  ) async {
    await _pump(tester, CourseMapLoaded(courseMapFixture(units: const [])));
    expect(find.text('This course has no topics yet.'), findsOneWidget);
  });

  for (final (code, panel) in [
    (ErrorCodes.notEnrolled, EmptyState),
    (ErrorCodes.network, ErrorRetry),
  ]) {
    testWidgets('L-1: wide course map keeps the $code panel in its column', (
      tester,
    ) async {
      await _pump(
        tester,
        CourseMapFailed(AppError(code)),
        size: const Size(1280, 800),
      );
      expect(
        tester.getSize(find.byType(panel)).width,
        lessThanOrEqualTo(AppSize.readingColumn),
      );
    });
  }

  final failures = <(String, String, String, String)>[
    (
      ErrorCodes.notEnrolled,
      'No course yet',
      "You're not enrolled in a course yet.",
      '',
    ),
    (
      ErrorCodes.network,
      "Couldn't load your course",
      'Check your connection and try again.',
      'Retry',
    ),
    (
      ErrorCodes.internal,
      "Couldn't load your course",
      'Something went wrong. Try again.',
      'Retry',
    ),
  ];
  for (final (code, title, body, retry) in failures) {
    testWidgets('L-1: $code failure shows its copy', (tester) async {
      await _pump(tester, CourseMapFailed(AppError(code)));
      expect(find.text(title), findsOneWidget);
      expect(find.text(body), findsOneWidget);
      expect(find.text('Retry'), retry.isEmpty ? findsNothing : findsOneWidget);
    });
  }

  testWidgets('L-1: Retry calls the cubit retry', (tester) async {
    final cubit = courseMapCubit(
      const CourseMapFailed(AppError(ErrorCodes.network)),
    );
    await _pump(tester, cubit.state, cubit: cubit);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    verify(cubit.retry).called(1);
  });

  testWidgets('S-10: unenrolled student can enter an activation code', (
    tester,
  ) async {
    await _pump(
      tester,
      const CourseMapFailed(AppError(ErrorCodes.notEnrolled)),
    );

    await tester.tap(find.text('Enter activation code'));
    await tester.pumpAndSettle();

    expect(find.text('activation form'), findsOneWidget);
  });

  testWidgets('S-10: network failure has no activation action', (tester) async {
    await _pump(tester, const CourseMapFailed(AppError(ErrorCodes.network)));

    expect(find.text('Enter activation code'), findsNothing);
  });

  const buyBody =
      'Your access has ended. Buy the course again or enter an activation '
      'code.';

  testWidgets('PAY-02: web expired shows buy copy and both actions', (
    tester,
  ) async {
    await _pump(
      tester,
      const CourseMapFailed(AppError(ErrorCodes.accessExpired)),
    );

    expect(find.text('Access ended'), findsOneWidget);
    expect(find.text(buyBody), findsOneWidget);
    expect(find.text('Browse courses'), findsOneWidget);
    expect(find.text('Enter activation code'), findsOneWidget);
  });

  testWidgets('PAY-02: web expired Browse courses opens the catalogue', (
    tester,
  ) async {
    await _pump(
      tester,
      const CourseMapFailed(AppError(ErrorCodes.accessExpired)),
    );

    await tester.tap(find.text('Browse courses'));
    await tester.pumpAndSettle();

    expect(find.text('catalogue page'), findsOneWidget);
  });

  testWidgets('PAY-02: web expired activation code opens the form', (
    tester,
  ) async {
    await _pump(
      tester,
      const CourseMapFailed(AppError(ErrorCodes.accessExpired)),
    );

    await tester.tap(find.text('Enter activation code'));
    await tester.pumpAndSettle();

    expect(find.text('activation form'), findsOneWidget);
  });

  testWidgets('PAY-02: access app expired shows no buy or activation action', (
    tester,
  ) async {
    await _pump(
      tester,
      const CourseMapFailed(AppError(ErrorCodes.accessExpired)),
      accessApp: true,
    );

    expect(find.text('Access ended'), findsOneWidget);
    expect(
      find.text('Your access has ended. Contact your teacher.'),
      findsOneWidget,
    );
    expect(find.text('Browse courses'), findsNothing);
    expect(find.text('Enter activation code'), findsNothing);
  });
}
