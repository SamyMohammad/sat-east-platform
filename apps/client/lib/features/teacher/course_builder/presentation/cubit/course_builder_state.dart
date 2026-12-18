import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/course_tree.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/node_kind.dart';

sealed class CourseBuilderState extends Equatable {
  const CourseBuilderState();
  @override
  List<Object?> get props => const [];
}

final class CourseBuilderLoading extends CourseBuilderState {
  const CourseBuilderLoading();
}

/// What it takes to put a sibling list back as it was before a reorder.
final class ReorderUndo extends Equatable {
  const ReorderUndo(this.kind, this.parentId, this.ids);
  final NodeKind kind;
  final String parentId;
  final List<String> ids;
  @override
  List<Object?> get props => [kind, parentId, ids];
}

final class CourseBuilderLoaded extends CourseBuilderState {
  CourseBuilderLoaded({
    required List<TeacherCourse> courses,
    required this.tree,
    this.busyId,
    this.lastError,
    this.selectedTopicId,
    this.filter = BuilderFilter.all,
    Set<String> collapsedUnitIds = const {},
    this.publishWarningTopicId,
    this.pendingUndo,
  }) : courses = List.unmodifiable(courses),
       collapsedUnitIds = Set.unmodifiable(collapsedUnitIds);
  final List<TeacherCourse> courses;
  final CourseTree? tree;
  final String? busyId;
  final AppError? lastError;
  final String? selectedTopicId;
  final BuilderFilter filter;
  final Set<String> collapsedUnitIds;

  /// Topic whose publish is held back by the "steps are short" warning.
  final String? publishWarningTopicId;

  /// Set after a successful reorder so the screen can offer Undo.
  final ReorderUndo? pendingUndo;

  /// Topic drag and the menu's Move up/down work only on the full list of an
  /// expanded unit; a filtered or collapsed list would corrupt the order.
  bool canReorderTopics(String unitId) =>
      filter == BuilderFilter.all && !collapsedUnitIds.contains(unitId);

  bool isCollapsed(String unitId) => collapsedUnitIds.contains(unitId);

  BuilderTopic? get selectedTopic {
    final id = selectedTopicId;
    return id == null ? null : tree?.topicById(id);
  }

  CourseBuilderLoaded copyWith({
    CourseTree? tree,
    String? busyId,
    AppError? lastError,
    String? selectedTopicId,
    BuilderFilter? filter,
    Set<String>? collapsedUnitIds,
    String? publishWarningTopicId,
    ReorderUndo? pendingUndo,
    bool clearError = false,
    bool clearSelection = false,
    bool clearWarning = false,
    bool clearUndo = false,
  }) => CourseBuilderLoaded(
    courses: courses,
    tree: tree ?? this.tree,
    busyId: busyId ?? this.busyId,
    lastError: clearError ? null : lastError ?? this.lastError,
    selectedTopicId: clearSelection
        ? null
        : selectedTopicId ?? this.selectedTopicId,
    filter: filter ?? this.filter,
    collapsedUnitIds: collapsedUnitIds ?? this.collapsedUnitIds,
    publishWarningTopicId: clearWarning
        ? null
        : publishWarningTopicId ?? this.publishWarningTopicId,
    pendingUndo: clearUndo ? null : pendingUndo ?? this.pendingUndo,
  );

  /// A fresh state on [next] that keeps this one's view settings (selection,
  /// filter, collapsed units, warning). The selection and warning are dropped
  /// when the new tree no longer has that topic.
  CourseBuilderLoaded carriedTo(
    CourseTree? next, {
    List<TeacherCourse>? courses,
    String? busyId,
    AppError? lastError,
    ReorderUndo? pendingUndo,
  }) {
    final selected = selectedTopicId;
    final warning = publishWarningTopicId;
    final keepSelected = selected != null && next?.topicById(selected) != null;
    final keepWarning =
        warning != null && next?.topicById(warning)?.isPublished == false;
    return CourseBuilderLoaded(
      courses: courses ?? this.courses,
      tree: next,
      busyId: busyId,
      lastError: lastError,
      selectedTopicId: keepSelected ? selected : null,
      filter: filter,
      collapsedUnitIds: collapsedUnitIds,
      publishWarningTopicId: keepWarning ? warning : null,
      pendingUndo: pendingUndo,
    );
  }

  @override
  List<Object?> get props => [
    courses,
    tree,
    busyId,
    lastError,
    selectedTopicId,
    filter,
    collapsedUnitIds,
    publishWarningTopicId,
    pendingUndo,
  ];
}

final class CourseBuilderFailed extends CourseBuilderState {
  const CourseBuilderFailed(this.error);
  final AppError error;
  @override
  List<Object?> get props => [error];
}
