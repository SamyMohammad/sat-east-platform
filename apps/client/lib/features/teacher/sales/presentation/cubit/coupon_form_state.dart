import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/teacher_course.dart';

enum FormCoursesPhase { loading, loaded, error }

/// The coupon form: its course choices and the save in flight.
final class CouponFormState extends Equatable {
  const CouponFormState({
    this.coursesPhase = FormCoursesPhase.loading,
    this.courses = const [],
    this.coursesError,
    this.saving = false,
    this.saved = false,
    this.error,
  });

  final FormCoursesPhase coursesPhase;
  final List<TeacherCourse> courses;
  final AppError? coursesError;
  final bool saving;
  final bool saved;

  /// Why the last save failed; the dialog shows it and keeps the input.
  final AppError? error;

  @override
  List<Object?> get props => [
    coursesPhase,
    courses,
    coursesError,
    saving,
    saved,
    error,
  ];
}
