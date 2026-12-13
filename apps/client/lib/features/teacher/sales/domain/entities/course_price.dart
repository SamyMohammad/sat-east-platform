import 'package:equatable/equatable.dart';

/// One course with its current EGP `full` price (`teacher_list_prices`).
/// [amountMinor] and [currency] are null while no price is set.
class CoursePrice extends Equatable {
  const CoursePrice({
    required this.courseId,
    required this.code,
    required this.title,
    required this.isPublished,
    this.amountMinor,
    this.currency,
  });

  final String courseId;
  final String code;
  final String title;
  final bool isPublished;
  final int? amountMinor;
  final String? currency;

  bool get hasPrice => amountMinor != null && currency != null;

  CoursePrice withAmount(int amountMinor) => CoursePrice(
    courseId: courseId,
    code: code,
    title: title,
    isPublished: isPublished,
    amountMinor: amountMinor,
    currency: currency ?? 'EGP',
  );

  @override
  List<Object?> get props => [
    courseId,
    code,
    title,
    isPublished,
    amountMinor,
    currency,
  ];
}
