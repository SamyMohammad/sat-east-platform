import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/catalogue/domain/repositories/catalogue_repository.dart';
import 'package:sat_east_client/features/catalogue/domain/usecases/check_course_preview.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/course_page_state.dart';
import 'package:sat_east_client/features/payments/domain/entities/purchase_status.dart';
import 'package:sat_east_client/features/payments/domain/usecases/get_course_purchase_status.dart';

class CoursePageCubit extends Cubit<CoursePageState> {
  CoursePageCubit(this._repository, this._checkPreview, this._purchaseStatus)
    : super(const CoursePageLoading());

  final CatalogueRepository _repository;
  final CheckCoursePreview _checkPreview;
  final GetCoursePurchaseStatus _purchaseStatus;
  String? _slug;
  bool _signedIn = false;
  bool _purchaseEnabled = false;
  int _loadVersion = 0;

  Future<void> load(
    String slug, {
    bool signedIn = false,
    bool purchaseEnabled = Env.enablePurchase,
  }) async {
    if (isClosed) return;
    final version = ++_loadVersion;
    _slug = slug;
    _signedIn = signedIn;
    _purchaseEnabled = purchaseEnabled;
    emit(const CoursePageLoading());
    final result = await _repository.getCoursePage(slug);
    if (isClosed || version != _loadVersion) return;
    switch (result) {
      case Success(:final value):
        final preview = await _checkPreview(value, signedIn: signedIn);
        if (isClosed || version != _loadVersion) return;
        switch (preview) {
          case Success(value: final canPreview):
            final purchase = signedIn && purchaseEnabled
                ? await _loadPurchase(value.id)
                : null;
            if (isClosed || version != _loadVersion) return;
            emit(
              CoursePageLoaded(
                value,
                canPreview: canPreview,
                purchase: purchase,
              ),
            );
          case Failure(:final error):
            emit(CoursePageFailed(error));
        }
      case Failure(:final error):
        emit(CoursePageFailed(error));
    }
  }

  // A failed lookup must not break the page: the default CTA applies.
  Future<PurchaseStatus?> _loadPurchase(String courseId) async =>
      switch (await _purchaseStatus(courseId)) {
        Success(:final value) => value,
        Failure() => null,
      };

  Future<void> retry() async {
    if (_slug case final slug?) {
      await load(slug, signedIn: _signedIn, purchaseEnabled: _purchaseEnabled);
    }
  }
}
