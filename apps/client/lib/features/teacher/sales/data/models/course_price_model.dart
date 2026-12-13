import 'package:sat_east_client/features/teacher/sales/domain/entities/course_price.dart';

/// Parses `teacher_list_prices`. Throws [FormatException] on bad input.
List<CoursePrice> coursePricesFromJson(Object? raw) {
  if (raw is! List) throw const FormatException('prices');
  return [
    for (final row in raw)
      row is Map
          ? _coursePrice(row.cast<String, Object?>())
          : throw const FormatException('price row'),
  ];
}

CoursePrice _coursePrice(Map<String, Object?> json) {
  final amount = json['amount_minor'];
  final currency = json['currency'];
  if (amount != null && amount is! int) {
    throw const FormatException('amount_minor');
  }
  if (currency != null && currency is! String) {
    throw const FormatException('currency');
  }
  return CoursePrice(
    courseId: _string(json, 'course_id'),
    code: _string(json, 'code'),
    title: _string(json, 'title'),
    isPublished: json['is_published'] is bool
        ? json['is_published']! as bool
        : throw const FormatException('is_published'),
    amountMinor: amount as int?,
    currency: currency as String?,
  );
}

String _string(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is String && value.isNotEmpty) return value;
  throw FormatException(key);
}
