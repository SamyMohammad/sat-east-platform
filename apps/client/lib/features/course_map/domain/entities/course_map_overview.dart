import 'package:equatable/equatable.dart';

import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';

/// A course map plus the step the student is on in its continue topic.
///
/// [step] is null when there is no continue topic, the course is a preview,
/// or the topic could not be read; the map still renders without it.
class CourseMapOverview extends Equatable {
  const CourseMapOverview({required this.map, this.step});

  final CourseMap map;
  final CurrentStep? step;

  @override
  List<Object?> get props => [map, step];
}
