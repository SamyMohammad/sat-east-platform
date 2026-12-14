import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/repositories/course_builder_repository.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/activation_codes_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/generate_codes_state.dart';

class GenerateCodesCubit extends Cubit<GenerateCodesState> {
  GenerateCodesCubit(this._codes, this._courses)
    : super(const GenerateCodesState());

  final ActivationCodesRepository _codes;
  final CourseBuilderRepository _courses;

  /// Every course, drafts included (S4-8), for the course dropdown.
  Future<void> loadCourses() async {
    if (isClosed) return;
    emit(const GenerateCodesState());
    final result = await _courses.listCourses();
    if (isClosed) return;
    switch (result) {
      case Success(:final value):
        emit(
          GenerateCodesState(
            coursesPhase: GenerateCoursesPhase.loaded,
            courses: value,
          ),
        );
      case Failure(:final error):
        emit(
          GenerateCodesState(
            coursesPhase: GenerateCoursesPhase.error,
            coursesError: error,
          ),
        );
    }
  }

  /// Ignored while a call runs, so a double tap cannot make two batches.
  Future<void> generate({
    required String courseId,
    required int count,
    required String label,
  }) async {
    if (isClosed || state.generating) return;
    emit(
      GenerateCodesState(
        coursesPhase: state.coursesPhase,
        courses: state.courses,
        coursesError: state.coursesError,
        generating: true,
      ),
    );
    final result = await _codes.generate(
      courseId: courseId,
      count: count,
      label: label,
    );
    if (isClosed) return;
    emit(
      GenerateCodesState(
        coursesPhase: state.coursesPhase,
        courses: state.courses,
        coursesError: state.coursesError,
        batchId: result is Success<String> ? result.value : null,
        error: result is Failure<String> ? result.error : null,
      ),
    );
  }
}
