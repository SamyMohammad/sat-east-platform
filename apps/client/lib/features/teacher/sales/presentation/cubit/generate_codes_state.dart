import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/teacher_course.dart';

enum GenerateCoursesPhase { loading, loaded, error }

/// The generate dialog: its course choices and the call in flight.
final class GenerateCodesState extends Equatable {
  const GenerateCodesState({
    this.coursesPhase = GenerateCoursesPhase.loading,
    this.courses = const [],
    this.coursesError,
    this.generating = false,
    this.batchId,
    this.error,
  });

  final GenerateCoursesPhase coursesPhase;
  final List<TeacherCourse> courses;
  final AppError? coursesError;
  final bool generating;

  /// Set once a batch was made.
  final String? batchId;

  /// Why the last call failed.
  final AppError? error;

  @override
  List<Object?> get props => [
    coursesPhase,
    courses,
    coursesError,
    generating,
    batchId,
    error,
  ];
}
