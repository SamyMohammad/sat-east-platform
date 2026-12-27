import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/course_map/domain/usecases/get_course_map_overview.dart';
import 'package:sat_east_client/features/course_map/presentation/cubit/course_map_state.dart';

class CourseMapCubit extends Cubit<CourseMapState> {
  CourseMapCubit(this._getOverview) : super(const CourseMapLoading());

  final GetCourseMapOverview _getOverview;

  int _loadVersion = 0;
  CourseMap? _previous;
  String? _slug;

  /// A [quiet] load keeps what is on screen until the answer arrives, and
  /// keeps it when the answer is only a failure to get one.
  Future<void> load({String? slug, bool quiet = false}) async {
    if (isClosed) return;
    _slug = slug;
    final version = ++_loadVersion;
    if (!quiet && state is! CourseMapLoaded) emit(const CourseMapLoading());
    final result = await _getOverview(slug: slug);
    if (isClosed || version != _loadVersion) return;
    switch (result) {
      case Success(value: final overview):
        final value = overview.map;
        final previous = _previous;
        final locked = previous?.courseId == value.courseId
            ? {
                for (final unit in previous!.units)
                  for (final topic in unit.topics)
                    if (topic.status == TopicStatus.locked) topic.id,
              }
            : <String>{};
        final unlocked = {
          for (final unit in value.units)
            for (final topic in unit.topics)
              if (topic.status == TopicStatus.open && locked.contains(topic.id))
                topic.id,
        };
        _previous = value;
        emit(
          CourseMapLoaded(
            value,
            justUnlocked: Set.unmodifiable(unlocked),
            step: overview.step,
          ),
        );
      case Failure(:final error):
        if (!quiet || _isAccessAnswer(error)) emit(CourseMapFailed(error));
    }
  }

  bool _isAccessAnswer(AppError error) =>
      error.code == ErrorCodes.notEnrolled ||
      error.code == ErrorCodes.accessExpired;

  void acknowledgeUnlock() {
    if (isClosed) return;
    final current = state;
    if (current is CourseMapLoaded && current.justUnlocked.isNotEmpty) {
      emit(CourseMapLoaded(current.map, step: current.step));
    }
  }

  Future<void> retry() => load(slug: _slug);

  Future<void> refresh() => load(slug: _slug, quiet: true);
}
