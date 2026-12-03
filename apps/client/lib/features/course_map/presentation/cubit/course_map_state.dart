import 'package:equatable/equatable.dart';

import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';

sealed class CourseMapState extends Equatable {
  const CourseMapState();

  @override
  List<Object?> get props => const [];
}

final class CourseMapLoading extends CourseMapState {
  const CourseMapLoading();
}

final class CourseMapLoaded extends CourseMapState {
  const CourseMapLoaded(this.map, {this.justUnlocked = const {}, this.step});

  final CourseMap map;
  final Set<String> justUnlocked;

  /// The step the student is on in the continue topic; null when unknown.
  final CurrentStep? step;

  @override
  List<Object?> get props => [map, justUnlocked, step];
}

final class CourseMapFailed extends CourseMapState {
  const CourseMapFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
