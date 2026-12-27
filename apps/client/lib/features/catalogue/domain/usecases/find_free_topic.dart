import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/catalogue_course.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/course_page.dart';
import 'package:sat_east_client/features/catalogue/domain/repositories/catalogue_repository.dart';
import 'package:sat_east_client/features/catalogue/domain/usecases/check_course_preview.dart';

/// The slug of the first published course whose free topic this signed-in
/// student may preview ([CheckCoursePreview]); null when there is none.
class FindFreeTopic {
  const FindFreeTopic(this._catalogue, this._checkPreview);

  final CatalogueRepository _catalogue;
  final CheckCoursePreview _checkPreview;

  Future<Result<String?>> call() async {
    final List<CatalogueCourse> courses;
    switch (await _catalogue.getCatalogue()) {
      case Failure(:final error):
        return Failure(error);
      case Success(:final value):
        courses = value;
    }
    for (final course in courses) {
      final CoursePage page;
      switch (await _catalogue.getCoursePage(course.slug)) {
        case Failure(:final error):
          return Failure(error);
        case Success(:final value):
          page = value;
      }
      switch (await _checkPreview(page, signedIn: true)) {
        case Failure(:final error):
          return Failure(error);
        case Success(value: true):
          return Success(course.slug);
        case Success():
          break;
      }
    }
    return const Success(null);
  }
}
