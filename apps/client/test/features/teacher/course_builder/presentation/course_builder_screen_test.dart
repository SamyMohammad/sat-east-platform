import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_cubit.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/screens/course_builder_screen.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/screens/topic_detail_screen.dart';
import 'package:sat_east_client/features/teacher/shell/teacher_shell.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';

import '../../review/review_fixtures.dart';
import '../builder_fixtures.dart';

Future<FakeBuilderRepository> pumpBuilder(
  WidgetTester tester, {
  double width = 1280,
  double height = 1200,
  double textScale = 1,
  FakeBuilderRepository? repository,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final repo = repository ?? FakeBuilderRepository();
  final cubit = CourseBuilderCubit(repo);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await cubit.close();
  });
  await cubit.load('c1');
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: TeacherShell(
        child: BlocProvider.value(
          value: cubit,
          child: const CourseBuilderView(courseId: 'c1'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

Future<void> selectTopic(WidgetTester tester, String id) async {
  final row = find.byKey(ValueKey('topic-$id'));
  await tester.ensureVisible(row);
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

List<Map<String, Object?>> flagCalls(FakeBuilderRepository repo) =>
    repo.calls.where((c) => c.$1 == 'flags').map((c) => c.$2).toList();

Future<void> openMenu(WidgetTester tester, String id) async {
  final menu = find.byKey(ValueKey('menu-$id'));
  await tester.ensureVisible(menu);
  await tester.tap(menu);
  await tester.pumpAndSettle();
}

void main() {
  setUp(registerReviewFakes);
  tearDown(unregisterReviewFakes);
  testWidgets('C-3: topic Notes menu opens its teacher manager', (
    tester,
  ) async {
    final cubit = CourseBuilderCubit(FakeBuilderRepository());
    addTearDown(cubit.close);
    await cubit.load('c1');
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => TeacherShell(
            child: BlocProvider.value(
              value: cubit,
              child: const CourseBuilderView(courseId: 'c1'),
            ),
          ),
        ),
        GoRoute(
          path: '/teacher/courses/c1/topics/t1/notes',
          builder: (_, _) => const Scaffold(body: Text('Notes manager')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    );
    await tester.pumpAndSettle();
    await openMenu(tester, 't1');
    await tester.tap(find.text('Notes\u2026'));
    await tester.pumpAndSettle();
    expect(find.text('Notes manager'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('C-2: topic Videos menu opens its teacher manager', (
    tester,
  ) async {
    final cubit = CourseBuilderCubit(FakeBuilderRepository());
    addTearDown(cubit.close);
    await cubit.load('c1');
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => TeacherShell(
            child: BlocProvider.value(
              value: cubit,
              child: const CourseBuilderView(courseId: 'c1'),
            ),
          ),
        ),
        GoRoute(
          path: '/teacher/courses/c1/topics/t1/videos',
          builder: (_, _) => const Scaffold(body: Text('Videos manager')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    );
    await tester.pumpAndSettle();
    await openMenu(tester, 't1');
    await tester.tap(find.text('Videos\u2026'));
    await tester.pumpAndSettle();
    expect(find.text('Videos manager'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final width in [360.0, 768.0, 1280.0]) {
    testWidgets('C-1: numbered tree fits $width', (tester) async {
      await pumpBuilder(tester, width: width);
      expect(find.text('1.1'), findsOneWidget);
      expect(find.text('Linear equations'), findsOneWidget);
      expect(find.text('Draft'), findsWidgets);
      expect(find.text('Published'), findsWidgets);
      for (final label in ['Draft', 'Published']) {
        // AppChip owns label layout (it wraps only under large text scale),
        // so assert the label lays out on a single line at 1x.
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(label).first,
        );
        expect(
          paragraph
              .getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: label.length),
              )
              .length,
          1,
        );
      }
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('CRS-02: the header counts topics and fully ready ones', (
    tester,
  ) async {
    await pumpBuilder(tester);
    expect(
      find.text('2 topics, 1 fully ready. Students follow this order.'),
      findsOneWidget,
    );
  });
  testWidgets('CRS-02: a selected topic expands its subtopics', (
    tester,
  ) async {
    await pumpBuilder(tester);
    expect(find.text('1.1.1'), findsNothing);
    await selectTopic(tester, 't1');
    expect(find.text('1.1.1'), findsOneWidget);
    expect(find.text('Basics'), findsOneWidget);
  });
  for (final (label, trigger, operation, parent) in [
    ('Add unit', 'Add unit', 'unit', 'c1'),
    ('Add topic', 'Add topic to Algebra', 'topic', 'u1'),
    ('Add subtopic', 'Add subtopic', 'subtopic', 't1'),
  ]) {
    testWidgets('C-1: $label submits entered title', (tester) async {
      final repo = await pumpBuilder(tester);
      if (operation == 'subtopic') await selectTopic(tester, 't1');
      final add = find.text(trigger).first;
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'New title');
      await tester.tap(find.widgetWithText(FilledButton, label));
      await tester.pumpAndSettle();
      expect(repo.calls.where((c) => c.$1 == operation).single.$2, {
        'id': null,
        'parent': parent,
        'title': 'New title',
      });
    });
  }
  testWidgets('C-1: rows show plural counts', (tester) async {
    await pumpBuilder(tester);
    expect(find.text('2 subtopics'), findsOneWidget);
    expect(find.text('0 subtopics'), findsOneWidget);
    expect(find.text('2 topics'), findsOneWidget);
    expect(find.text('0 topics'), findsOneWidget);
  });
  testWidgets('C-1: singular counts', (tester) async {
    final repo = FakeBuilderRepository()
      ..tree = Success(builderTreeVariant(dropT2: true));
    await pumpBuilder(tester, repository: repo);
    expect(find.text('1 topic'), findsOneWidget);
    expect(find.text('2 subtopics'), findsOneWidget);
  });
  for (final (kind, id, code, title) in [
    ('unit', 'u2', '2', 'Geometry'),
    ('topic', 't2', '1.2', 'Quadratics'),
    ('subtopic', 's1', '1.1.1', 'Basics'),
  ]) {
    testWidgets('C-1: deleting $kind requires confirmation', (tester) async {
      final repo = await pumpBuilder(tester);
      if (kind == 'subtopic') await selectTopic(tester, 't1');
      await openMenu(tester, id);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.text("Delete $code $title? This can't be undone."),
        findsOneWidget,
      );
      expect(repo.calls.where((call) => call.$1 == 'delete'), isEmpty);

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(repo.calls.where((call) => call.$1 == 'delete'), isEmpty);

      await openMenu(tester, id);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      final call = repo.calls.where((call) => call.$1 == 'delete').single;
      expect(call.$2, equals({'kind': kind, 'id': id}));
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('CRS-02: unpublish does not ask publish confirmation', (
    tester,
  ) async {
    final repo = await pumpBuilder(tester);
    await selectTopic(tester, 't2');
    await tapVisible(tester, find.byKey(const ValueKey('publish-t2')));
    expect(find.byType(AlertDialog), findsNothing);
    expect(flagCalls(repo).single, {
      'id': 't2',
      'published': false,
      'preview': null,
    });
  });
  for (final width in [360.0, 1280.0]) {
    testWidgets('CRS-02: menu Rename opens the title dialog at $width', (
      tester,
    ) async {
      final repo = await pumpBuilder(tester, width: width);
      await openMenu(tester, 't1');
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Linear equations'), findsWidgets);
      await tester.enterText(find.byType(TextFormField), 'Renamed');
      await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
      await tester.pumpAndSettle();
      expect(repo.calls.where((c) => c.$1 == 'topic').single.$2, {
        'id': 't1',
        'parent': 'u1',
        'title': 'Renamed',
      });
    });
  }
  testWidgets('CRS-02: the panel renames inline with the kept keys', (
    tester,
  ) async {
    final repo = await pumpBuilder(tester);
    await selectTopic(tester, 't1');
    await tapVisible(tester, find.byKey(const ValueKey('rename-t1')));
    await tester.enterText(find.byKey(const ValueKey('title-t1')), 'Inline');
    await tapVisible(tester, find.byKey(const ValueKey('save-t1')));
    expect(repo.calls.where((c) => c.$1 == 'topic').single.$2, {
      'id': 't1',
      'parent': 'u1',
      'title': 'Inline',
    });
  });
  testWidgets('C-1: menu Move down submits the new sibling order', (
    tester,
  ) async {
    final repo = await pumpBuilder(tester);
    await openMenu(tester, 't1');
    await tester.tap(find.byKey(const ValueKey('move-down-t1')));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.$1 == 'reorder').single.$2, {
      'kind': 'topic',
      'parent': 'u1',
      'ids': ['t2', 't1'],
    });
  });
  testWidgets('CRS-03: Move up is disabled for the first topic', (
    tester,
  ) async {
    final repo = await pumpBuilder(tester);
    await openMenu(tester, 't1');
    final item = tester.widget<PopupMenuItem<String>>(
      find.byKey(const ValueKey('move-up-t1')),
    );
    expect(item.enabled, isFalse);
    expect(repo.calls.where((c) => c.$1 == 'reorder'), isEmpty);
  });
  testWidgets('CRS-03: reorder is disabled under a filter with a hint', (
    tester,
  ) async {
    await pumpBuilder(tester);
    await tester.tap(find.text('Needs content 1'));
    await tester.pumpAndSettle();
    expect(find.text('Quadratics'), findsNothing);
    await openMenu(tester, 't1');
    for (final key in ['move-up-t1', 'move-down-t1']) {
      final item = tester.widget<PopupMenuItem<String>>(
        find.byKey(ValueKey(key)),
      );
      expect(item.enabled, isFalse);
    }
    expect(find.byTooltip('Show all topics to reorder'), findsWidgets);
  });
  testWidgets('CRS-03: a reorder offers Undo, which restores the order', (
    tester,
  ) async {
    final repo = await pumpBuilder(tester);
    await openMenu(tester, 't1');
    await tester.tap(find.byKey(const ValueKey('move-down-t1')));
    await tester.pumpAndSettle();
    expect(find.text('Order changed.'), findsOneWidget);
    repo.calls.clear();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(repo.calls.firstWhere((c) => c.$1 == 'reorder').$2, {
      'kind': 'topic',
      'parent': 'u1',
      'ids': ['t1', 't2'],
    });
  });
  testWidgets('C-1: drag callback uses the already-adjusted destination', (
    tester,
  ) async {
    final repo = await pumpBuilder(tester);
    expect(find.byTooltip('Show all topics to reorder'), findsNothing);
    final list = tester.widget<ReorderableListView>(
      find.byKey(const ValueKey('siblings-topic-u1')),
    );
    list.onReorderItem!(0, 1);
    await tester.pumpAndSettle();
    final call = repo.calls.where((call) => call.$1 == 'reorder').single;
    expect(
      call.$2,
      equals({
        'kind': 'topic',
        'parent': 'u1',
        'ids': ['t2', 't1'],
      }),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('C-1: in-use delete is disabled with a reason', (tester) async {
    final repo = await pumpBuilder(tester);
    await openMenu(tester, 't1');
    expect(find.text('In use'), findsOneWidget);
    final item = tester.widget<PopupMenuItem<String>>(
      find.ancestor(
        of: find.text('Delete'),
        matching: find.byType(PopupMenuItem<String>),
      ),
    );
    expect(item.enabled, isFalse);
    expect(repo.calls.where((c) => c.$1 == 'delete'), isEmpty);
  });
  testWidgets('CRS-02: the panel invites a pick before any selection', (
    tester,
  ) async {
    await pumpBuilder(tester);
    expect(
      find.text('Pick a topic to see what it still needs.'),
      findsOneWidget,
    );
  });
  testWidgets('CRS-02: the panel summarises and lists the five steps', (
    tester,
  ) async {
    await pumpBuilder(tester);
    await selectTopic(tester, 't1');
    expect(
      find.text(
        'Students would stop at Practice: it has only 4 of 10 required '
        'questions. 1 of 5 steps ready.',
      ),
      findsOneWidget,
    );
    for (final step in ['video', 'notes', 'practice', 'homework', 'quiz']) {
      expect(find.byKey(ValueKey('step-$step')), findsOneWidget);
    }
    expect(find.text('Add 6 more'), findsOneWidget);
    expect(find.text('Add 16 to practice'), findsOneWidget);
    expect(find.text('Upload'), findsOneWidget);
    expect(find.text('None published \u00b7 blocks students'), findsOneWidget);
  });
  testWidgets('CRS-02: a complete topic says so', (tester) async {
    await pumpBuilder(tester);
    await selectTopic(tester, 't2');
    expect(
      find.text(
        'Everything is in place. A student can go from the video to the '
        'quiz without a gap.',
      ),
      findsOneWidget,
    );
  });
  testWidgets('CRS-02: step cells carry readiness semantics at 1280', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpBuilder(tester);
    expect(
      find.bySemanticsLabel(RegExp('Practice blocks students')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('Homework below target')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp('Notes below target')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Video ready')), findsNWidgets(2));
    expect(find.text('4/10'), findsOneWidget);
    expect(find.text('None'), findsOneWidget);
    handle.dispose();
  });
  testWidgets('CRS-02: a narrow tree shows the text meter, not cells', (
    tester,
  ) async {
    await pumpBuilder(tester, width: 360);
    expect(find.text('1 of 5 steps ready'), findsOneWidget);
    expect(find.text('5 of 5 steps ready'), findsOneWidget);
    expect(find.text('Blocks students'), findsOneWidget);
    expect(find.text('4/10'), findsNothing);
  });
  testWidgets('C-1: publish requires confirmation for a complete topic', (
    tester,
  ) async {
    final repo = FakeBuilderRepository()
      ..tree = Success(builderTreeVariant(t1Readiness: completeReadiness));
    await pumpBuilder(tester, repository: repo);
    await selectTopic(tester, 't1');
    await tapVisible(tester, find.byKey(const ValueKey('publish-t1')));
    expect(
      find.text(
        'Publish 1.1 Linear equations? '
        'Students on the path will see it.',
      ),
      findsOneWidget,
    );
    expect(flagCalls(repo), isEmpty);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(flagCalls(repo), isEmpty);
    await tapVisible(tester, find.byKey(const ValueKey('publish-t1')));
    await tester.tap(find.widgetWithText(FilledButton, 'Publish'));
    await tester.pumpAndSettle();
    expect(flagCalls(repo).single, {
      'id': 't1',
      'published': true,
      'preview': null,
    });
  });
  testWidgets('CRS-02: an incomplete topic warns before publishing', (
    tester,
  ) async {
    final repo = await pumpBuilder(tester);
    await selectTopic(tester, 't1');
    await tapVisible(tester, find.byKey(const ValueKey('publish-t1')));
    expect(find.text('Students would get stuck at Practice'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(flagCalls(repo), isEmpty);
    await tapVisible(tester, find.text('Publish anyway'));
    expect(flagCalls(repo).single, {
      'id': 't1',
      'published': true,
      'preview': null,
    });
    expect(find.text('Publish anyway'), findsNothing);
  });
  testWidgets('CRS-02: Keep as draft dismisses the warning', (tester) async {
    final repo = await pumpBuilder(tester);
    await selectTopic(tester, 't1');
    await tapVisible(tester, find.byKey(const ValueKey('publish-t1')));
    await tapVisible(tester, find.text('Keep as draft'));
    expect(find.text('Publish anyway'), findsNothing);
    expect(flagCalls(repo), isEmpty);
  });
  testWidgets('C-1: free preview only changes its own flag', (tester) async {
    final repo = await pumpBuilder(tester);
    await selectTopic(tester, 't1');
    await tapVisible(tester, find.byKey(const ValueKey('preview-t1')));
    expect(flagCalls(repo).single, {
      'id': 't1',
      'published': null,
      'preview': true,
    });
  });
  testWidgets('CRS-02: the banner is absent when nothing live has gaps', (
    tester,
  ) async {
    await pumpBuilder(tester);
    expect(find.byType(AppBanner), findsNothing);
  });
  testWidgets('CRS-02: the banner flags a published incomplete topic', (
    tester,
  ) async {
    final repo = FakeBuilderRepository()
      ..tree = Success(builderTreeVariant(t1Published: true));
    await pumpBuilder(tester, repository: repo);
    expect(
      find.text(
        '1.1 Linear equations is live with gaps. Students stop at Practice.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Open 1.1'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('step-quiz')), findsOneWidget);
  });
  testWidgets('CRS-02: filters narrow the tree and show counts', (
    tester,
  ) async {
    await pumpBuilder(tester);
    expect(find.text('All topics 2'), findsOneWidget);
    expect(find.text('Needs content 1'), findsOneWidget);
    expect(find.text('Drafts 1'), findsOneWidget);
    await tester.tap(find.text('Drafts 1'));
    await tester.pumpAndSettle();
    expect(find.text('Linear equations'), findsOneWidget);
    expect(find.text('Quadratics'), findsNothing);
    await tester.tap(find.text('All topics 2'));
    await tester.pumpAndSettle();
    expect(find.text('Quadratics'), findsOneWidget);
  });
  testWidgets('CRS-02: a unit collapses and expands', (tester) async {
    await pumpBuilder(tester);
    await tester.tap(find.byKey(const ValueKey('unit-toggle-u1')));
    await tester.pumpAndSettle();
    expect(find.text('Linear equations'), findsNothing);
    expect(find.text('Add topic to Algebra'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('unit-toggle-u1')));
    await tester.pumpAndSettle();
    expect(find.text('Linear equations'), findsOneWidget);
  });
  // 840 is the narrowest split window (no sidebar below 1024); 1073 leaves
  // 840 px of content beside the sidebar and its divider.
  for (final (width, scale) in [
    (1280.0, 1.0),
    (1280.0, 2.0),
    (840.0, 1.0),
    (840.0, 2.0),
    (1073.0, 1.0),
    (1073.0, 2.0),
  ]) {
    testWidgets('CRS-02: no overflow at $width with ${scale}x text', (
      tester,
    ) async {
      await pumpBuilder(tester, width: width, textScale: scale);
      await selectTopic(tester, 't1');
      expect(find.text('Linear equations'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('CRS-02: the 1280 window shows all five columns per topic', (
    tester,
  ) async {
    await pumpBuilder(tester);
    expect(find.text('4/10'), findsOneWidget);
    expect(find.text('Practice'), findsWidgets);
    expect(find.text('Quiz'), findsWidgets);
    // Geometry has no topics, so only Algebra carries column headers.
    expect(find.text('Status'), findsOneWidget);
    expect(find.text('1 of 5 steps ready'), findsNothing);
  });
  for (final scale in [1.0, 2.0]) {
    testWidgets('CRS-02: step headers stay on one line at ${scale}x', (
      tester,
    ) async {
      await pumpBuilder(tester, textScale: scale);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.text('Homework').first,
      );
      expect(
        paragraph
            .getBoxesForSelection(
              const TextSelection(
                baseOffset: 0,
                extentOffset: 'Homework'.length,
              ),
            )
            .length,
        1,
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('CRS-02: Draft is an amber pill with no icon', (tester) async {
    await pumpBuilder(tester);
    final row = find.byKey(const ValueKey('topic-t1'));
    expect(
      find.descendant(of: row, matching: find.byIcon(AppIcons.edit)),
      findsNothing,
    );
    final pill = tester.widget<DecoratedBox>(
      find
          .ancestor(
            of: find.descendant(of: row, matching: find.text('Draft')),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect(
      (pill.decoration as BoxDecoration).color,
      AppColors.light.warm,
    );
  });
  testWidgets('CRS-02: the empty panel is plain text, not a nested card', (
    tester,
  ) async {
    await pumpBuilder(tester);
    expect(find.byType(EmptyState), findsNothing);
    expect(
      find.text('Pick a topic to see what it still needs.'),
      findsOneWidget,
    );
  });
  testWidgets('CRS-02: at 300 a step action stacks flush with its name', (
    tester,
  ) async {
    await pumpBuilder(tester);
    await selectTopic(tester, 't1');
    final step = find.byKey(const ValueKey('step-practice'));
    final name = tester.getTopLeft(
      find.descendant(of: step, matching: find.text('Practice')),
    );
    final action = tester.getTopLeft(
      find.descendant(of: step, matching: find.text('Add 6 more')),
    );
    expect(action.dx, closeTo(name.dx, 0.5));
    expect(action.dy, greaterThan(name.dy));
  });
  testWidgets('CRS-02: at 400 a step action sits at the end of the row', (
    tester,
  ) async {
    await pumpBuilder(tester, width: 1700);
    await selectTopic(tester, 't1');
    final step = find.byKey(const ValueKey('step-practice'));
    final name = tester.getTopLeft(
      find.descendant(of: step, matching: find.text('Practice')),
    );
    final action = tester.getRect(
      find.byKey(const ValueKey('step-action-practice')),
    );
    final row = tester.getRect(step);
    expect(action.left, greaterThan(name.dx + 100));
    expect(action.right, lessThanOrEqualTo(row.right));
    expect(action.center.dy, lessThan(row.bottom));
    expect(action.height, greaterThanOrEqualTo(AppSize.touchTarget - 1));
  });
  testWidgets('CRS-02: the panel code sits on the title baseline', (
    tester,
  ) async {
    await pumpBuilder(tester);
    await selectTopic(tester, 't1');
    double baseline(Finder finder) =>
        tester.getTopLeft(finder).dy +
        tester
            .renderObject<RenderParagraph>(finder)
            .computeDistanceToActualBaseline(TextBaseline.alphabetic);
    expect(
      baseline(find.text('1.1').last),
      closeTo(baseline(find.text('Linear equations').last), 0.5),
    );
  });
  testWidgets('CRS-02: the panel is 300 wide at 1280 and grows to 400', (
    tester,
  ) async {
    await pumpBuilder(tester);
    final panel = find.ancestor(
      of: find.text('Pick a topic to see what it still needs.'),
      matching: find.byType(DecoratedBox),
    );
    expect(tester.getSize(panel.last).width, 300);
    await pumpBuilder(tester, width: 1700);
    expect(
      tester
          .getSize(
            find
                .ancestor(
                  of: find.text('Pick a topic to see what it still needs.'),
                  matching: find.byType(DecoratedBox),
                )
                .last,
          )
          .width,
      400,
    );
  });
  testWidgets('CRS-02: a short window scrolls the page and reaches the panel', (
    tester,
  ) async {
    await pumpBuilder(tester, height: 400);
    expect(tester.takeException(), isNull);
    await selectTopic(tester, 't1');
    final publish = find.byKey(const ValueKey('publish-t1'));
    await tester.ensureVisible(publish);
    await tester.pumpAndSettle();
    await tester.tap(publish);
    await tester.pumpAndSettle();
    expect(find.text('Publish anyway'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('CRS-02: Publish is filled and Unpublish is the quiet action', (
    tester,
  ) async {
    await pumpBuilder(tester);
    await selectTopic(tester, 't1');
    expect(find.byKey(const ValueKey('publish-t1')), findsOneWidget);
    expect(
      tester.widget(find.byKey(const ValueKey('publish-t1'))),
      isA<FilledButton>(),
    );
    await selectTopic(tester, 't2');
    expect(
      tester.widget(find.byKey(const ValueKey('publish-t2'))),
      isA<OutlinedButton>(),
    );
  });
  testWidgets('CRS-03: without a mouse the drag handle is always visible', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpBuilder(tester);
    final grip = find.byKey(const ValueKey('grip-t1'));
    expect(tester.widget<AnimatedOpacity>(grip).opacity, 1);
    expect(find.bySemanticsLabel(RegExp('Drag to reorder')), findsWidgets);
    handle.dispose();
  });
  testWidgets('CRS-03: with a mouse the handle shows on row hover only', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(5, 5));
    addTearDown(mouse.removePointer);
    await pumpBuilder(tester);
    final grip = find.byKey(const ValueKey('grip-t1'));
    final before = tester.getTopLeft(find.text('Linear equations'));
    expect(tester.widget<AnimatedOpacity>(grip).opacity, 0);
    expect(find.bySemanticsLabel(RegExp('Drag to reorder')), findsWidgets);
    await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('topic-t1'))),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(grip).opacity, 1);
    expect(
      tester
          .widget<AnimatedOpacity>(find.byKey(const ValueKey('grip-t2')))
          .opacity,
      0,
    );
    expect(tester.getTopLeft(find.text('Linear equations')), before);
    handle.dispose();
  });
  testWidgets('CRS-03: keyboard focus inside a row reveals its handle', (
    tester,
  ) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(5, 5));
    addTearDown(mouse.removePointer);
    await pumpBuilder(tester);
    final grip = find.byKey(const ValueKey('grip-t1'));
    expect(tester.widget<AnimatedOpacity>(grip).opacity, 0);
    Focus.of(
      tester.element(
        find.descendant(
          of: find.byKey(const ValueKey('topic-t1')),
          matching: find.text('Linear equations'),
        ),
      ),
    ).requestFocus();
    await tester.pumpAndSettle();
    final focus = FocusManager.instance.primaryFocus;
    expect(focus, isNotNull);
    expect(tester.widget<AnimatedOpacity>(grip).opacity, 1);
  });
  testWidgets('CRS-02: at 360 a tap opens the topic page and back reloads', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 1200);
    addTearDown(tester.view.reset);
    final repo = FakeBuilderRepository();
    getIt.registerFactory<CourseBuilderCubit>(() => CourseBuilderCubit(repo));
    addTearDown(getIt.unregister<CourseBuilderCubit>);
    final router = GoRouter(
      initialLocation: '/teacher/courses/c1',
      routes: [
        GoRoute(
          path: '/teacher/courses/:courseId',
          builder: (_, s) => TeacherShell(
            child: CourseBuilderScreen(courseId: s.pathParameters['courseId']),
          ),
        ),
        GoRoute(
          path: '/teacher/courses/:courseId/topics/:topicId',
          builder: (_, s) => TeacherShell(
            child: TopicDetailScreen(
              courseId: s.pathParameters['courseId']!,
              topicId: s.pathParameters['topicId']!,
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    );
    await tester.pumpAndSettle();
    await selectTopic(tester, 't1');
    expect(find.byKey(const ValueKey('step-quiz')), findsOneWidget);
    final before = repo.calls.where((c) => c.$1 == 'tree').length;
    await tester.tap(find.byKey(const ValueKey('topic-back')));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.$1 == 'tree').length, greaterThan(before));
    expect(find.text('Linear equations'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final (code, message) in [
    (ErrorCodes.inUse, "This item is in use and can't be deleted."),
    (ErrorCodes.forbidden, 'Only the teacher can change the course.'),
    (
      ErrorCodes.invalidInput,
      "That change wasn't saved. Reload and try again.",
    ),
    (ErrorCodes.network, "Couldn't save. Check your connection and try again."),
  ]) {
    testWidgets('C-1: $code shows safe SnackBar copy', (tester) async {
      final repo = FakeBuilderRepository()
        ..mutation = Failure(AppError(code, 'secret raw text'));
      await pumpBuilder(tester, repository: repo);
      await openMenu(tester, 't1');
      await tester.tap(find.byKey(const ValueKey('move-down-t1')));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect(find.text('secret raw text'), findsNothing);
    });
  }
  testWidgets('C-1: failed load offers a working retry', (tester) async {
    final repo = FakeBuilderRepository()
      ..tree = const Failure(AppError(ErrorCodes.network));
    await pumpBuilder(tester, repository: repo);
    expect(find.text('Retry'), findsOneWidget);
    repo.tree = Success(builderTree);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Linear equations'), findsOneWidget);
  });
  testWidgets('C-1: empty course list explains empty state', (tester) async {
    await pumpBuilder(
      tester,
      repository: FakeBuilderRepository()..courses = const Success([]),
    );
    expect(find.text('No courses yet.'), findsOneWidget);
  });
  testWidgets('staff_preview: Preview opens the course map by slug', (
    tester,
  ) async {
    final repo = FakeBuilderRepository();
    getIt.registerFactory<CourseBuilderCubit>(() => CourseBuilderCubit(repo));
    addTearDown(getIt.unregister<CourseBuilderCubit>);
    final router = GoRouter(
      initialLocation: '/teacher/courses/c1',
      routes: [
        GoRoute(
          path: '/teacher/courses/:courseId',
          builder: (_, s) => TeacherShell(
            child: CourseBuilderScreen(courseId: s.pathParameters['courseId']),
          ),
        ),
        GoRoute(
          path: '/courses',
          builder: (_, s) =>
              Scaffold(body: Text('map:${s.uri.queryParameters['course']}')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preview as a student'));
    await tester.pumpAndSettle();
    expect(find.text('map:sat'), findsOneWidget);
  });

  testWidgets('C-1: entry replaces URL and dropdown switches courses', (
    tester,
  ) async {
    final repo = FakeBuilderRepository();
    getIt.registerFactory<CourseBuilderCubit>(() => CourseBuilderCubit(repo));
    addTearDown(getIt.unregister<CourseBuilderCubit>);
    final router = GoRouter(
      initialLocation: '/teacher',
      routes: [
        GoRoute(
          path: '/teacher',
          builder: (_, _) => const TeacherShell(child: CourseBuilderScreen()),
        ),
        GoRoute(
          path: '/teacher/courses/:courseId',
          builder: (_, s) => TeacherShell(
            child: CourseBuilderScreen(courseId: s.pathParameters['courseId']),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    );
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      '/teacher/courses/c1',
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EST Math').last);
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      '/teacher/courses/c2',
    );
    expect(
      repo.calls.where((call) => call.$1 == 'tree').map((call) => call.$2),
      contains(equals({'courseId': 'c2'})),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
