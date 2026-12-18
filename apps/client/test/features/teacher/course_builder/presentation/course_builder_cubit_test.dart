import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/course_tree.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/node_kind.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_cubit.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_state.dart';

import '../builder_fixtures.dart';

void main() {
  late FakeBuilderRepository repo;
  late CourseBuilderCubit cubit;
  setUp(() {
    repo = FakeBuilderRepository();
    cubit = CourseBuilderCubit(repo);
  });
  tearDown(() => cubit.close());

  test('C-1: loads courses and first tree', () async {
    await cubit.load(null);
    final state = cubit.state as CourseBuilderLoaded;
    expect(state.tree, builderTree);
    expect(state.courses, builderCourses);
    expect(repo.calls.map((call) => [call.$1, call.$2]), [
      ['list', <String, Object?>{}],
      [
        'tree',
        {'courseId': 'c1'},
      ],
    ]);
  });
  test('C-1: explicit course is loaded', () async {
    await cubit.load('c2');
    expect(repo.calls.last.$1, 'tree');
    expect(repo.calls.last.$2, equals({'courseId': 'c2'}));
  });
  test('C-1: empty catalogue has an explicit empty state', () async {
    repo.courses = const Success([]);
    await cubit.load(null);
    expect((cubit.state as CourseBuilderLoaded).tree, isNull);
    expect(repo.calls.length, 1);
  });
  for (final target in ['courses', 'tree']) {
    test('C-1: load maps $target failure', () async {
      if (target == 'courses') {
        repo.courses = const Failure(AppError(ErrorCodes.forbidden));
      } else {
        repo.tree = const Failure(AppError(ErrorCodes.forbidden));
      }
      await cubit.load('c1');
      expect(
        (cubit.state as CourseBuilderFailed).error.code,
        ErrorCodes.forbidden,
      );
    });
  }
  final actions = <String, Future<void> Function(CourseBuilderCubit)>{
    'add unit': (c) => c.addUnit('New unit'),
    'add topic': (c) => c.addTopic('u1', 'New topic'),
    'add subtopic': (c) => c.addSubtopic('t1', 'New subtopic'),
    'rename unit': (c) => c.rename(NodeKind.unit, 'u1', 'New title'),
    'rename topic': (c) => c.rename(NodeKind.topic, 't1', 'New title'),
    'rename subtopic': (c) => c.rename(NodeKind.subtopic, 's1', 'New title'),
    'delete': (c) => c.delete(NodeKind.topic, 't2'),
    'flags': (c) => c.setFlags('t1', isFreePreview: true),
    'reorder': (c) => c.reorder(NodeKind.topic, 'u1', ['t2', 't1']),
  };
  for (final action in actions.entries) {
    test('C-1: ${action.key} reloads after success', () async {
      await cubit.load('c1');
      repo.calls.clear();
      await action.value(cubit);
      expect(repo.calls.length, 2);
      expect(repo.calls.last.$1, 'tree');
      expect(repo.calls.last.$2, equals({'courseId': 'c1'}));
      final loaded = cubit.state as CourseBuilderLoaded;
      expect(loaded.busyId, isNull);
      expect(loaded.lastError, isNull);
      expect(loaded.tree, builderTree);
    });
    test('C-1: ${action.key} preserves tree on failure', () async {
      await cubit.load('c1');
      repo
        ..write = const Failure(AppError(ErrorCodes.inUse))
        ..mutation = const Failure(AppError(ErrorCodes.inUse))
        ..flags = const Failure(AppError(ErrorCodes.inUse));
      repo.calls.clear();
      await action.value(cubit);
      final loaded = cubit.state as CourseBuilderLoaded;
      expect(loaded.tree, builderTree);
      expect(loaded.lastError?.code, ErrorCodes.inUse);
      expect(loaded.busyId, isNull);
      expect(repo.calls.length, 1);
    });
  }
  test('C-1: rename resolves correct parent at each level', () async {
    await cubit.load('c1');
    for (final (kind, id, parent) in [
      (NodeKind.unit, 'u1', 'c1'),
      (NodeKind.topic, 't1', 'u1'),
      (NodeKind.subtopic, 's1', 't1'),
    ]) {
      await cubit.rename(kind, id, 'Title');
      expect(repo.calls[repo.calls.length - 2].$2, {
        'id': id,
        'parent': parent,
        'title': 'Title',
      });
    }
  });
  test('C-1: reorder is optimistic and rolls back', () async {
    await cubit.load('c1');
    final pending = Completer<Result<void>>();
    repo.pending = pending.future;
    final future = cubit.reorder(NodeKind.topic, 'u1', ['t2', 't1']);
    final optimistic = cubit.state as CourseBuilderLoaded;
    expect(optimistic.tree!.units.first.topics.map((t) => t.id), ['t2', 't1']);
    expect(optimistic.tree!.units.first.topics.map((t) => t.sort), [1, 2]);
    expect(optimistic.busyId, 'u1');
    pending.complete(const Failure(AppError(ErrorCodes.network)));
    await future;
    expect((cubit.state as CourseBuilderLoaded).tree, builderTree);
  });
  test('C-1: all levels reorder without mutating the old tree', () {
    for (final (kind, parent, ids) in [
      (NodeKind.unit, 'c1', ['u2', 'u1']),
      (NodeKind.topic, 'u1', ['t2', 't1']),
      (NodeKind.subtopic, 't1', ['s2', 's1']),
    ]) {
      final next = builderTree.reordered(kind, parent, ids);
      expect(next!.childIds(kind, parent), ids);
    }
    expect(builderTree.units.first.id, 'u1');
    expect(builderTree.units.first.topics.first.id, 't1');
  });
  test('C-1: malformed reorder is rejected before sending', () async {
    await cubit.load('c1');
    repo.calls.clear();
    await cubit.reorder(NodeKind.topic, 'u1', ['t1', 't1']);
    expect(repo.calls, isEmpty);
    expect(
      (cubit.state as CourseBuilderLoaded).lastError?.code,
      ErrorCodes.invalidInput,
    );
  });
  for (final (kind, parent, valid) in [
    (NodeKind.unit, 'c1', ['u1', 'u2']),
    (NodeKind.topic, 'u1', ['t1', 't2']),
    (NodeKind.subtopic, 't1', ['s1', 's2']),
  ]) {
    test('C-1: $kind rejects missing, extra and foreign reorder IDs', () {
      for (final ids in [
        valid.take(1).toList(),
        [...valid, 'extra'],
        [valid.first, 'foreign'],
        [valid.first, valid.first],
      ]) {
        expect(builderTree.reordered(kind, parent, ids), isNull);
      }
      expect(builderTree.reordered(kind, 'unknown', valid), isNull);
    });
  }
  test('C-1: unknown rename target produces an input failure', () async {
    await cubit.load('c1');
    repo.calls.clear();
    await cubit.rename(NodeKind.topic, 'unknown', 'Title');
    expect(repo.calls, isEmpty);
    expect(
      (cubit.state as CourseBuilderLoaded).lastError?.code,
      ErrorCodes.invalidInput,
    );
  });
  test('C-1: closing during a write does not emit or refresh', () async {
    await cubit.load('c1');
    repo.calls.clear();
    final pending = Completer<Result<void>>();
    repo.pending = pending.future;
    final future = cubit.reorder(NodeKind.topic, 'u1', ['t2', 't1']);
    await cubit.close();
    pending.complete(const Success(null));
    await expectLater(future, completes);
    expect(repo.calls.map((call) => call.$1), ['reorder']);
  });
  test('C-1: mutation reload failure stays visible', () async {
    await cubit.load('c1');
    repo.tree = const Failure(AppError(ErrorCodes.network));
    await cubit.addUnit('New');
    expect(
      (cubit.state as CourseBuilderLoaded).lastError?.code,
      ErrorCodes.network,
    );
  });
  test('C-1: overlapping writes are ignored', () async {
    await cubit.load('c1');
    final pending = Completer<Result<void>>();
    repo.pending = pending.future;
    final future = cubit.reorder(NodeKind.unit, 'c1', ['u2', 'u1']);
    await cubit.addUnit('Ignored');
    expect(repo.calls.where((c) => c.$1 == 'unit'), isEmpty);
    pending.complete(const Success(null));
    await future;
  });
  test('C-1: late load does not overwrite the next course', () async {
    final pending = Completer<Result<CourseTree>>();
    repo.pendingTree = pending.future;
    final started = Completer<void>();
    repo.onTree = started.complete;
    final first = cubit.load('c1');
    await started.future;
    repo
      ..onTree = null
      ..pendingTree = null;
    await cubit.load('c2');
    final latest = cubit.state;
    pending.complete(const Failure(AppError(ErrorCodes.network)));
    await first;
    expect(cubit.state, same(latest));
  });
  test('C-1: closing while loading does not emit', () async {
    final pending = Completer<Result<CourseTree>>();
    repo.pendingTree = pending.future;
    final started = Completer<void>();
    repo.onTree = started.complete;
    final future = cubit.load('c1');
    await started.future;
    repo.onTree = null;
    await cubit.close();
    pending.complete(Success(builderTree));
    await expectLater(future, completes);
  });

  group('CRS-02: view state', () {
    CourseBuilderLoaded loaded() => cubit.state as CourseBuilderLoaded;

    test(
      'selectTopic selects, ignores unknown ids and clears on null',
      () async {
        await cubit.load('c1');
        cubit.selectTopic('t2');
        expect(loaded().selectedTopicId, 't2');
        cubit.selectTopic('nope');
        expect(loaded().selectedTopicId, 't2');
        cubit.selectTopic(null);
        expect(loaded().selectedTopicId, isNull);
      },
    );
    test('selectTopic works while a write is busy', () async {
      await cubit.load('c1');
      final pending = Completer<Result<void>>();
      repo.pending = pending.future;
      final future = cubit.reorder(NodeKind.topic, 'u1', ['t2', 't1']);
      cubit.selectTopic('t2');
      expect(loaded().selectedTopicId, 't2');
      expect(loaded().busyId, 'u1');
      pending.complete(const Success(null));
      await future;
      expect(loaded().selectedTopicId, 't2');
      expect(loaded().busyId, isNull);
    });
    test('selecting another topic drops the publish warning', () async {
      repo.tree = Success(builderTreeVariant());
      await cubit.load('c1');
      cubit.selectTopic('t1');
      await cubit.publish('t1');
      expect(loaded().publishWarningTopicId, 't1');
      cubit.selectTopic('t1');
      expect(loaded().publishWarningTopicId, 't1');
      cubit.selectTopic('t2');
      expect(loaded().publishWarningTopicId, isNull);
    });
    test(
      'selecting a topic reveals it: expands its unit, resets a filter',
      () async {
        await cubit.load('c1');
        cubit
          ..setFilter(BuilderFilter.drafts)
          ..toggleUnit('u1')
          ..selectTopic('t2');
        expect(loaded().filter, BuilderFilter.all);
        expect(loaded().collapsedUnitIds, isEmpty);
        cubit
          ..setFilter(BuilderFilter.drafts)
          ..selectTopic('t1');
        expect(loaded().filter, BuilderFilter.drafts);
      },
    );
    test('setFilter, toggleUnit, collapseAll and expandAll', () async {
      await cubit.load('c1');
      cubit.setFilter(BuilderFilter.needsContent);
      expect(loaded().filter, BuilderFilter.needsContent);
      cubit.toggleUnit('u1');
      expect(loaded().collapsedUnitIds, {'u1'});
      cubit.toggleUnit('u1');
      expect(loaded().collapsedUnitIds, isEmpty);
      cubit.collapseAll();
      expect(loaded().collapsedUnitIds, {'u1', 'u2'});
      cubit.expandAll();
      expect(loaded().collapsedUnitIds, isEmpty);
    });
    test('view methods do nothing before a tree is loaded', () {
      cubit
        ..selectTopic('t1')
        ..setFilter(BuilderFilter.drafts)
        ..toggleUnit('u1')
        ..collapseAll()
        ..expandAll()
        ..dismissPublishWarning();
      expect(cubit.state, isA<CourseBuilderLoading>());
    });
    test('view changes clear a stale error so it is not shown twice', () async {
      await cubit.load('c1');
      repo.mutation = const Failure(AppError(ErrorCodes.network));
      await cubit.reorder(NodeKind.topic, 'u1', ['t2', 't1']);
      expect(loaded().lastError, isNotNull);
      cubit.setFilter(BuilderFilter.drafts);
      expect(loaded().lastError, isNull);
    });
    test('selection, filter and collapse survive a reload', () async {
      await cubit.load('c1');
      cubit
        ..selectTopic('t1')
        ..setFilter(BuilderFilter.drafts)
        ..toggleUnit('u2');
      await cubit.load('c1');
      expect(loaded().selectedTopicId, 't1');
      expect(loaded().filter, BuilderFilter.drafts);
      expect(loaded().collapsedUnitIds, {'u2'});
    });
    test('selection, filter and collapse survive a write', () async {
      await cubit.load('c1');
      cubit
        ..selectTopic('t1')
        ..setFilter(BuilderFilter.needsContent)
        ..toggleUnit('u2');
      await cubit.rename(NodeKind.topic, 't2', 'New');
      expect(loaded().selectedTopicId, 't1');
      expect(loaded().filter, BuilderFilter.needsContent);
      expect(loaded().collapsedUnitIds, {'u2'});
    });
    test('selection is dropped when the topic is gone after a write', () async {
      await cubit.load('c1');
      cubit.selectTopic('t2');
      repo.tree = Success(builderTreeVariant(dropT2: true));
      await cubit.delete(NodeKind.topic, 't2');
      expect(loaded().selectedTopicId, isNull);
    });
    test('a failed reload then a retry restores the view settings', () async {
      await cubit.load('c1');
      cubit
        ..selectTopic('t1')
        ..setFilter(BuilderFilter.drafts)
        ..toggleUnit('u2');
      repo.tree = const Failure(AppError(ErrorCodes.network));
      await cubit.load('c1');
      expect(cubit.state, isA<CourseBuilderFailed>());
      repo.tree = Success(builderTree);
      await cubit.load('c1');
      expect(loaded().selectedTopicId, 't1');
      expect(loaded().filter, BuilderFilter.drafts);
      expect(loaded().collapsedUnitIds, {'u2'});
    });
    test('an overtaken load does not lose the view settings', () async {
      await cubit.load('c1');
      cubit
        ..setFilter(BuilderFilter.needsContent)
        ..toggleUnit('u1');
      final pending = Completer<Result<CourseTree>>();
      repo.pendingTree = pending.future;
      final started = Completer<void>();
      repo.onTree = started.complete;
      final first = cubit.load('c1');
      await started.future;
      repo
        ..onTree = null
        ..pendingTree = null;
      await cubit.load('c1');
      pending.complete(Success(builderTree));
      await first;
      expect(loaded().filter, BuilderFilter.needsContent);
      expect(loaded().collapsedUnitIds, {'u1'});
    });
    test('switching course resets the view but keeps the filter', () async {
      await cubit.load('c1');
      cubit
        ..selectTopic('t1')
        ..setFilter(BuilderFilter.drafts)
        ..toggleUnit('u1');
      repo.tree = Success(builderTreeVariant(courseId: 'c2'));
      await cubit.load('c2');
      expect(loaded().selectedTopicId, isNull);
      expect(loaded().collapsedUnitIds, isEmpty);
      expect(loaded().publishWarningTopicId, isNull);
      expect(loaded().filter, BuilderFilter.drafts);
    });
  });

  group('CRS-03: move up and down', () {
    CourseBuilderLoaded loaded() => cubit.state as CourseBuilderLoaded;
    List<(String, Map<String, Object?>)> reorders() =>
        repo.calls.where((c) => c.$1 == 'reorder').toList();

    test('moveDown and moveUp submit the full sibling list', () async {
      await cubit.load('c1');
      await cubit.moveDown(NodeKind.topic, 't1');
      expect(reorders().single.$2, {
        'kind': 'topic',
        'parent': 'u1',
        'ids': ['t2', 't1'],
      });
      repo.calls.clear();
      await cubit.moveUp(NodeKind.topic, 't2');
      expect(reorders().single.$2['ids'], ['t2', 't1']);
    });
    test('moves work for units and subtopics', () async {
      await cubit.load('c1');
      await cubit.moveDown(NodeKind.unit, 'u1');
      await cubit.moveDown(NodeKind.subtopic, 's1');
      expect(reorders().map((c) => c.$2), [
        {
          'kind': 'unit',
          'parent': 'c1',
          'ids': ['u2', 'u1'],
        },
        {
          'kind': 'subtopic',
          'parent': 't1',
          'ids': ['s2', 's1'],
        },
      ]);
    });
    test(
      'moveUp at the first index and moveDown at the last do nothing',
      () async {
        await cubit.load('c1');
        repo.calls.clear();
        await cubit.moveUp(NodeKind.topic, 't1');
        await cubit.moveDown(NodeKind.topic, 't2');
        await cubit.moveUp(NodeKind.unit, 'u1');
        expect(repo.calls, isEmpty);
        expect(loaded().lastError, isNull);
      },
    );
    test('topics do not move under a filter or in a collapsed unit', () async {
      await cubit.load('c1');
      repo.calls.clear();
      cubit.setFilter(BuilderFilter.drafts);
      await cubit.moveDown(NodeKind.topic, 't1');
      cubit
        ..setFilter(BuilderFilter.all)
        ..toggleUnit('u1');
      await cubit.moveDown(NodeKind.topic, 't1');
      expect(repo.calls, isEmpty);
      expect(loaded().canReorderTopics('u1'), isFalse);
    });
    test('an unknown node is an input failure', () async {
      await cubit.load('c1');
      await cubit.moveUp(NodeKind.topic, 'nope');
      expect(loaded().lastError?.code, ErrorCodes.invalidInput);
    });
    test('a move is ignored while another write is busy', () async {
      await cubit.load('c1');
      final pending = Completer<Result<void>>();
      repo.pending = pending.future;
      final first = cubit.reorder(NodeKind.unit, 'c1', ['u2', 'u1']);
      await cubit.moveDown(NodeKind.topic, 't1');
      expect(reorders().length, 1);
      pending.complete(const Success(null));
      await first;
    });
    test('a failed move keeps the tree and reports the error', () async {
      await cubit.load('c1');
      repo.mutation = const Failure(AppError(ErrorCodes.forbidden));
      await cubit.moveDown(NodeKind.topic, 't1');
      expect(loaded().tree, builderTree);
      expect(loaded().lastError?.code, ErrorCodes.forbidden);
      expect(loaded().pendingUndo, isNull);
    });
  });

  group('CRS-03: undo reorder', () {
    CourseBuilderLoaded loaded() => cubit.state as CourseBuilderLoaded;

    test('a reorder offers undo, and undo restores the old order', () async {
      await cubit.load('c1');
      await cubit.moveDown(NodeKind.topic, 't1');
      expect(loaded().pendingUndo, isNotNull);
      repo.calls.clear();
      await cubit.undoReorder();
      expect(repo.calls.first.$1, 'reorder');
      expect(repo.calls.first.$2, {
        'kind': 'topic',
        'parent': 'u1',
        'ids': ['t1', 't2'],
      });
      expect(loaded().pendingUndo, isNull);
    });
    test('undo does nothing when there is nothing to undo', () async {
      await cubit.load('c1');
      repo.calls.clear();
      await cubit.undoReorder();
      expect(repo.calls, isEmpty);
    });
    test('another write clears the undo offer', () async {
      await cubit.load('c1');
      await cubit.moveDown(NodeKind.topic, 't1');
      await cubit.rename(NodeKind.topic, 't1', 'Renamed');
      expect(loaded().pendingUndo, isNull);
    });
    test('a failed undo reports the error', () async {
      await cubit.load('c1');
      await cubit.moveDown(NodeKind.topic, 't1');
      repo.mutation = const Failure(AppError(ErrorCodes.network));
      await cubit.undoReorder();
      expect(loaded().lastError?.code, ErrorCodes.network);
    });
  });

  group('CRS-02: publish', () {
    CourseBuilderLoaded loaded() => cubit.state as CourseBuilderLoaded;
    List<Map<String, Object?>> flags() =>
        repo.calls.where((c) => c.$1 == 'flags').map((c) => c.$2).toList();

    test('a complete draft asks for confirmation, then publishes', () async {
      repo.tree = Success(builderTreeVariant(t1Readiness: completeReadiness));
      await cubit.load('c1');
      var asked = 0;
      await cubit.publish(
        't1',
        confirm: () async {
          asked++;
          return true;
        },
      );
      expect(asked, 1);
      expect(flags().single, {'id': 't1', 'published': true, 'preview': null});
      expect(loaded().publishWarningTopicId, isNull);
    });
    test('declining the confirmation publishes nothing', () async {
      repo.tree = Success(builderTreeVariant(t1Readiness: completeReadiness));
      await cubit.load('c1');
      await cubit.publish('t1', confirm: () async => false);
      expect(flags(), isEmpty);
    });
    test('an incomplete draft sets the warning and does not publish', () async {
      await cubit.load('c1');
      var asked = 0;
      await cubit.publish(
        't1',
        confirm: () async {
          asked++;
          return true;
        },
      );
      expect(asked, 0);
      expect(flags(), isEmpty);
      expect(loaded().publishWarningTopicId, 't1');
    });
    test('a published topic is unpublished without a question', () async {
      await cubit.load('c1');
      var asked = 0;
      await cubit.publish(
        't2',
        confirm: () async {
          asked++;
          return true;
        },
      );
      expect(asked, 0);
      expect(flags().single, {'id': 't2', 'published': false, 'preview': null});
    });
    test('publishAnyway clears the warning and publishes', () async {
      await cubit.load('c1');
      await cubit.publish('t1');
      await cubit.publishAnyway('t1');
      expect(flags().single, {'id': 't1', 'published': true, 'preview': null});
      expect(loaded().publishWarningTopicId, isNull);
    });
    test('dismissPublishWarning keeps the topic a draft', () async {
      await cubit.load('c1');
      await cubit.publish('t1');
      cubit.dismissPublishWarning();
      expect(loaded().publishWarningTopicId, isNull);
      expect(flags(), isEmpty);
    });
    test('a failed publish keeps the warning cleared and reports it', () async {
      await cubit.load('c1');
      await cubit.publish('t1');
      repo.flags = const Failure(AppError(ErrorCodes.forbidden));
      await cubit.publishAnyway('t1');
      expect(loaded().lastError?.code, ErrorCodes.forbidden);
      expect(loaded().tree, builderTree);
    });
    test('an unknown topic is ignored', () async {
      await cubit.load('c1');
      await cubit.publish('nope');
      await cubit.publishAnyway('nope');
      expect(flags(), isEmpty);
    });
  });
}
