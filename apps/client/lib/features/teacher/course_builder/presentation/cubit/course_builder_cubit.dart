import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/course_tree.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/node_kind.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/repositories/course_builder_repository.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_state.dart';

class CourseBuilderCubit extends Cubit<CourseBuilderState> {
  CourseBuilderCubit(this._repository) : super(const CourseBuilderLoading());
  final CourseBuilderRepository _repository;
  var _generation = 0;

  /// The last Loaded state that had a tree. A reload shows Loading in
  /// between and may fail or be overtaken, so the view settings (filter,
  /// collapsed units, selection) are restored from here, not from `state`.
  CourseBuilderLoaded? _lastLoaded;

  @override
  void onChange(Change<CourseBuilderState> change) {
    super.onChange(change);
    if (change.nextState case final CourseBuilderLoaded loaded
        when loaded.tree != null) {
      _lastLoaded = loaded;
    }
  }

  Future<void> load(String? courseId) async {
    if (isClosed) {
      return;
    }
    final generation = ++_generation;
    final previous = _lastLoaded;
    emit(const CourseBuilderLoading());
    final courses = await _repository.listCourses();
    if (isClosed || generation != _generation) {
      return;
    }
    switch (courses) {
      case Failure(:final error):
        emit(CourseBuilderFailed(error));
      case Success(:final value):
        if (value.isEmpty) {
          emit(CourseBuilderLoaded(courses: value, tree: null));
          return;
        }
        final result = await _repository.getTree(courseId ?? value.first.id);
        if (isClosed || generation != _generation) {
          return;
        }
        switch (result) {
          case Failure(:final error):
            emit(CourseBuilderFailed(error));
          case Success(value: final tree):
            emit(_afterLoad(previous, value, tree));
        }
    }
  }

  /// The same course keeps the view settings; another course starts clean
  /// but keeps the filter.
  CourseBuilderLoaded _afterLoad(
    CourseBuilderLoaded? previous,
    List<TeacherCourse> courses,
    CourseTree tree,
  ) {
    if (previous == null) {
      return CourseBuilderLoaded(courses: courses, tree: tree);
    }
    if (previous.tree?.courseId == tree.courseId) {
      return previous.carriedTo(tree, courses: courses);
    }
    return CourseBuilderLoaded(
      courses: courses,
      tree: tree,
      filter: previous.filter,
    );
  }

  // View changes read `state` directly (not `_loaded`) so they still work
  // while a write is in flight.
  CourseBuilderLoaded? get _view => switch (state) {
    CourseBuilderLoaded(:final tree) when tree != null && !isClosed =>
      state as CourseBuilderLoaded,
    _ => null,
  };

  /// Selects a topic for the detail panel, or clears the selection with
  /// null. An unknown id is ignored. Its unit is expanded and a filter that
  /// would hide it is reset to All.
  void selectTopic(String? topicId) {
    final current = _view;
    if (current == null) {
      return;
    }
    if (topicId == null) {
      emit(
        current.copyWith(
          clearSelection: true,
          clearWarning: true,
          clearError: true,
        ),
      );
      return;
    }
    final tree = current.tree!;
    final topic = tree.topicById(topicId);
    final unitId = tree.parentOf(NodeKind.topic, topicId);
    if (topic == null || unitId == null) {
      return;
    }
    final collapsed = {...current.collapsedUnitIds}..remove(unitId);
    emit(
      current.copyWith(
        selectedTopicId: topicId,
        collapsedUnitIds: collapsed,
        filter: current.filter.matches(topic) ? null : BuilderFilter.all,
        clearWarning: current.selectedTopicId != topicId,
        clearError: true,
      ),
    );
  }

  void setFilter(BuilderFilter filter) {
    final current = _view;
    if (current != null) {
      emit(current.copyWith(filter: filter, clearError: true));
    }
  }

  void toggleUnit(String unitId) {
    final current = _view;
    if (current == null) {
      return;
    }
    final collapsed = {...current.collapsedUnitIds};
    if (!collapsed.remove(unitId)) {
      collapsed.add(unitId);
    }
    emit(current.copyWith(collapsedUnitIds: collapsed, clearError: true));
  }

  void collapseAll() {
    final current = _view;
    if (current != null) {
      emit(
        current.copyWith(
          collapsedUnitIds: {for (final u in current.tree!.units) u.id},
          clearError: true,
        ),
      );
    }
  }

  void expandAll() {
    final current = _view;
    if (current != null) {
      emit(current.copyWith(collapsedUnitIds: const {}, clearError: true));
    }
  }

  void dismissPublishWarning() {
    final current = _view;
    if (current != null) {
      emit(current.copyWith(clearWarning: true, clearError: true));
    }
  }

  Future<void> addUnit(String title) async {
    final current = _loaded;
    if (current == null) {
      return;
    }
    final courseId = current.tree!.courseId;
    await _mutate(
      courseId,
      () => _repository.upsertUnit(courseId: courseId, title: title),
    );
  }

  Future<void> addTopic(String unitId, String title) => _mutate(
    unitId,
    () => _repository.upsertTopic(unitId: unitId, title: title),
  );
  Future<void> addSubtopic(String topicId, String title) => _mutate(
    topicId,
    () => _repository.upsertSubtopic(topicId: topicId, title: title),
  );
  Future<void> rename(NodeKind kind, String id, String title) async {
    final current = _loaded;
    if (current == null) {
      return;
    }
    final parent = current.tree!.parentOf(kind, id);
    if (parent == null) {
      _invalid(current);
      return;
    }
    await _mutate(
      id,
      () => switch (kind) {
        NodeKind.unit => _repository.upsertUnit(
          id: id,
          courseId: parent,
          title: title,
        ),
        NodeKind.topic => _repository.upsertTopic(
          id: id,
          unitId: parent,
          title: title,
        ),
        NodeKind.subtopic => _repository.upsertSubtopic(
          id: id,
          topicId: parent,
          title: title,
        ),
      },
    );
  }

  Future<void> reorder(NodeKind kind, String parentId, List<String> ids) =>
      _reorder(kind, parentId, ids, recordUndo: true);

  /// Swaps a node with its previous sibling. Does nothing at the start of
  /// the list, or for a topic while the list is filtered or collapsed.
  Future<void> moveUp(NodeKind kind, String id) => _move(kind, id, -1);

  /// Swaps a node with its next sibling. Does nothing at the end of the list,
  /// or for a topic while the list is filtered or collapsed.
  Future<void> moveDown(NodeKind kind, String id) => _move(kind, id, 1);

  /// Puts the last reordered list back as it was. Does nothing when there is
  /// nothing to undo.
  Future<void> undoReorder() async {
    final undo = _loaded?.pendingUndo;
    if (undo == null) {
      return;
    }
    await _reorder(undo.kind, undo.parentId, undo.ids, recordUndo: false);
  }

  Future<void> _move(NodeKind kind, String id, int delta) async {
    final current = _loaded;
    if (current == null) {
      return;
    }
    final tree = current.tree!;
    final parent = tree.parentOf(kind, id);
    final ids = parent == null ? null : tree.childIds(kind, parent);
    if (parent == null || ids == null) {
      _invalid(current);
      return;
    }
    if (kind == NodeKind.topic && !current.canReorderTopics(parent)) {
      return;
    }
    final from = ids.indexOf(id);
    final to = from + delta;
    if (to < 0 || to >= ids.length) {
      return;
    }
    final next = [...ids];
    next.insert(to, next.removeAt(from));
    await _reorder(kind, parent, next, recordUndo: true);
  }

  Future<void> _reorder(
    NodeKind kind,
    String parentId,
    List<String> ids, {
    required bool recordUndo,
  }) async {
    final current = _loaded;
    if (current == null) {
      return;
    }
    final before = current.tree!.childIds(kind, parentId);
    final optimistic = current.tree!.reordered(kind, parentId, ids);
    if (optimistic == null || before == null) {
      _invalid(current);
      return;
    }
    await _mutate(
      parentId,
      () => _repository.reorder(kind, parentId, ids),
      optimistic: optimistic,
      undo: recordUndo ? ReorderUndo(kind, parentId, before) : null,
    );
  }

  Future<void> delete(NodeKind kind, String id) =>
      _mutate(id, () => _repository.delete(kind, id));
  Future<void> setFlags(
    String topicId, {
    bool? isPublished,
    bool? isFreePreview,
  }) => _mutate(
    topicId,
    () => _repository.setFlags(
      topicId,
      isPublished: isPublished,
      isFreePreview: isFreePreview,
    ),
  );

  /// Publishes or unpublishes a topic. A draft with a short step only sets
  /// the publish warning (see [publishAnyway]). A complete draft first asks
  /// [confirm]; the publish goes ahead only when it returns true. Unpublishing
  /// needs no confirmation.
  Future<void> publish(
    String topicId, {
    Future<bool> Function()? confirm,
  }) async {
    final current = _loaded;
    final topic = current?.tree!.topicById(topicId);
    if (current == null || topic == null) {
      return;
    }
    if (topic.isPublished) {
      await setFlags(topicId, isPublished: false);
      return;
    }
    if (topic.needsContent) {
      emit(
        current.copyWith(
          publishWarningTopicId: topicId,
          clearUndo: true,
          clearError: true,
        ),
      );
      return;
    }
    if (confirm != null) {
      final confirmed = await confirm();
      if (isClosed || !confirmed) {
        return;
      }
    }
    await setFlags(topicId, isPublished: true);
  }

  /// Publishes a topic after the teacher accepted the "steps are short"
  /// warning.
  Future<void> publishAnyway(String topicId) async {
    final current = _loaded;
    if (current == null || current.tree!.topicById(topicId) == null) {
      return;
    }
    emit(current.copyWith(clearWarning: true, clearError: true));
    await setFlags(topicId, isPublished: true);
  }

  CourseBuilderLoaded? get _loaded => switch (state) {
    CourseBuilderLoaded(:final tree, busyId: null)
        when tree != null && !isClosed =>
      state as CourseBuilderLoaded,
    _ => null,
  };

  /// The newest loaded state: view changes (selection, filter) made while a
  /// write was in flight must survive its result.
  CourseBuilderLoaded _latest(CourseBuilderLoaded fallback) =>
      state is CourseBuilderLoaded ? state as CourseBuilderLoaded : fallback;

  void _invalid(CourseBuilderLoaded current) => emit(
    current.carriedTo(
      current.tree,
      lastError: const AppError(ErrorCodes.invalidInput),
    ),
  );

  Future<void> _mutate<T>(
    String busyId,
    Future<Result<T>> Function() write, {
    CourseTree? optimistic,
    ReorderUndo? undo,
  }) async {
    final current = _loaded;
    if (current == null) {
      return;
    }
    final generation = _generation;
    emit(current.carriedTo(optimistic ?? current.tree, busyId: busyId));
    final result = await write();
    if (isClosed || generation != _generation) {
      return;
    }
    if (result case Failure(:final error)) {
      emit(_latest(current).carriedTo(current.tree, lastError: error));
      return;
    }
    final refreshed = await _repository.getTree(current.tree!.courseId);
    if (isClosed || generation != _generation) {
      return;
    }
    switch (refreshed) {
      case Success(:final value):
        emit(_latest(current).carriedTo(value, pendingUndo: undo));
      case Failure(:final error):
        emit(
          _latest(current).carriedTo(
            optimistic ?? current.tree,
            lastError: error,
          ),
        );
    }
  }
}
