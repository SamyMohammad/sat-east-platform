import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/course_page.dart';
import 'package:sat_east_client/features/payments/domain/entities/purchase_status.dart';

sealed class CoursePageState extends Equatable {
  const CoursePageState();

  @override
  List<Object?> get props => const [];
}

final class CoursePageLoading extends CoursePageState {
  const CoursePageLoading();
}

final class CoursePageLoaded extends CoursePageState {
  const CoursePageLoaded(
    this.data, {
    this.canPreview = false,
    this.purchase,
  });

  final CoursePage data;
  final bool canPreview;

  /// Null when signed out, purchase is off, or the lookup failed.
  final PurchaseStatus? purchase;

  @override
  List<Object?> get props => [data, canPreview, purchase];
}

final class CoursePageFailed extends CoursePageState {
  const CoursePageFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
