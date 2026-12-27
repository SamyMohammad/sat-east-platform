import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/course_map/domain/repositories/course_map_repository.dart';
import 'package:sat_east_client/features/skills/domain/entities/skills_overview.dart';
import 'package:sat_east_client/features/skills/domain/repositories/skills_repository.dart';
import 'package:sat_east_client/features/skills/presentation/cubit/skills_state.dart';

class SkillsCubit extends Cubit<SkillsState> {
  SkillsCubit(this._skills, this._courseMap) : super(const SkillsLoading());

  final SkillsRepository _skills;
  final CourseMapRepository _courseMap;

  String? _courseId;
  Set<String> _practiceOpen = const {};
  Set<String> _lockedTopics = const {};
  int _loadVersion = 0;

  /// Loads the skills of [courseId], or of the student's current course (the
  /// one the course map shows) when null. A [quiet] load keeps what is on
  /// screen until the answer arrives, and keeps it when the answer is only a
  /// failure to get one.
  Future<void> load({String? courseId, bool quiet = false}) async {
    if (isClosed) return;
    final version = ++_loadVersion;
    // Loaded and empty content stays visible while it refreshes.
    if (!quiet && state is SkillsFailed) emit(const SkillsLoading());
    var id = courseId ?? _courseId;
    if (id != _courseId) {
      _practiceOpen = const {};
      _lockedTopics = const {};
    }
    Future<void>? topicRefresh;
    if (id == null) {
      final course = await _courseMap.getCourseMap();
      if (isClosed || version != _loadVersion) return;
      switch (course) {
        case Success(:final value):
          id = value.courseId;
          _keepTopicAccess(value);
        case Failure(:final error):
          _fail(error, quiet: quiet);
          return;
      }
    } else if (courseId == null) {
      // Beside the skills request, so a slow map never holds the page.
      topicRefresh = _refreshTopicAccess(id, version);
    }
    _courseId = id;
    final result = await _skills.load(id);
    if (isClosed || version != _loadVersion) return;
    switch (result) {
      case Success(:final value):
        emit(
          value.summary.gradedAnswers == 0
              ? const SkillsEmpty()
              : _loaded(value, id),
        );
      case Failure(:final error):
        _fail(error, quiet: quiet);
    }
    await topicRefresh;
  }

  void _fail(AppError error, {required bool quiet}) {
    final accessAnswer =
        error.code == ErrorCodes.notEnrolled ||
        error.code == ErrorCodes.accessExpired;
    if (!quiet || accessAnswer) emit(SkillsFailed(error));
  }

  /// Picks up topics unlocked or passed since the last load; a failure keeps
  /// what was known.
  Future<void> _refreshTopicAccess(String courseId, int version) async {
    final course = await _courseMap.getCourseMap();
    if (isClosed || version != _loadVersion) return;
    if (course case Success(:final value) when value.courseId == courseId) {
      _keepTopicAccess(value);
      if (state case SkillsLoaded(
        :final overview,
        courseId: final shownId,
      ) when shownId == courseId) {
        emit(_loaded(overview, courseId));
      }
    }
  }

  void _keepTopicAccess(CourseMap map) {
    _practiceOpen = Set.unmodifiable(map.practiceOpenTopicIds);
    _lockedTopics = Set.unmodifiable(map.lockedTopicIds);
  }

  SkillsLoaded _loaded(SkillsOverview overview, String courseId) =>
      SkillsLoaded(
        overview,
        courseId,
        practiceOpen: _practiceOpen,
        lockedTopics: _lockedTopics,
      );

  Future<void> retry() => load();

  Future<void> refresh() => load(quiet: true);
}
