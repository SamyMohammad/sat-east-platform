import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map_overview.dart';
import 'package:sat_east_client/features/course_map/domain/repositories/course_map_repository.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/repositories/topic_repository.dart';

/// Loads the course map and, for an enrolled student (not a preview) with a
/// continue topic, the step they are on in it. A failed topic read degrades
/// to no step.
class GetCourseMapOverview {
  GetCourseMapOverview(this._maps, this._topics);

  final CourseMapRepository _maps;
  final TopicRepository _topics;

  Future<Result<CourseMapOverview>> call({String? slug}) async {
    final mapResult = await _maps.getCourseMap(slug: slug);
    final CourseMap map;
    switch (mapResult) {
      case Success(:final value):
        map = value;
      case Failure(:final error):
        return Failure(error);
    }
    final next = map.continueTopic;
    if (map.access != CourseAccess.full || next == null) {
      return Success(CourseMapOverview(map: map));
    }
    final step = switch (await _topics.getTopic(next.topicId)) {
      Success(:final value) => currentStepOf(value),
      Failure() => null,
    };
    return Success(CourseMapOverview(map: map, step: step));
  }
}
