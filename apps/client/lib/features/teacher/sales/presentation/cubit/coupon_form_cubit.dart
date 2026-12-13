import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/repositories/course_builder_repository.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/coupons_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/coupon_form_state.dart';

class CouponFormCubit extends Cubit<CouponFormState> {
  CouponFormCubit(this._coupons, this._courses)
    : super(const CouponFormState());

  final CouponsRepository _coupons;
  final CourseBuilderRepository _courses;

  /// Every course, drafts included, for the course dropdown.
  Future<void> loadCourses() async {
    if (isClosed) return;
    emit(const CouponFormState());
    final result = await _courses.listCourses();
    if (isClosed) return;
    switch (result) {
      case Success(:final value):
        emit(
          CouponFormState(
            coursesPhase: FormCoursesPhase.loaded,
            courses: value,
          ),
        );
      case Failure(:final error):
        emit(
          CouponFormState(
            coursesPhase: FormCoursesPhase.error,
            coursesError: error,
          ),
        );
    }
  }

  /// Ignored while a save runs.
  Future<void> save(CouponDraft draft) async {
    if (isClosed || state.saving) return;
    emit(
      CouponFormState(
        coursesPhase: state.coursesPhase,
        courses: state.courses,
        coursesError: state.coursesError,
        saving: true,
      ),
    );
    final result = await _coupons.save(draft);
    if (isClosed) return;
    emit(
      CouponFormState(
        coursesPhase: state.coursesPhase,
        courses: state.courses,
        coursesError: state.coursesError,
        saved: result is Success<String>,
        error: result is Failure<String> ? result.error : null,
      ),
    );
  }
}
