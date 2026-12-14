import 'package:sat_east_client/features/teacher/sales/data/models/json_fields.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';

/// Parses `teacher_list_coupons`. Throws [FormatException] on bad input.
///
/// Lenient on purpose: any non-empty `code`, and a null `currency` on a fixed
/// amount, because coupons made in SQL can look like that and one such row
/// must not fail the whole list.
List<Coupon> couponsFromJson(Object? raw) {
  if (raw is! List) throw const FormatException('coupons');
  return [
    for (final row in raw)
      row is Map
          ? couponFromJson(row.cast<String, Object?>())
          : throw const FormatException('coupon row'),
  ];
}

Coupon couponFromJson(Map<String, Object?> json) {
  final percent = jsonOptInt(json, 'percent_off');
  final amount = jsonOptInt(json, 'amount_off_minor');
  if ((percent == null) == (amount == null)) {
    throw const FormatException('discount');
  }
  final status = CouponStatus.tryParse(jsonOptString(json, 'status'));
  if (status == null) throw const FormatException('status');
  return Coupon(
    id: jsonString(json, 'id'),
    code: jsonString(json, 'code'),
    courseId: jsonOptString(json, 'course_id'),
    courseTitle: jsonOptString(json, 'course_title'),
    discount: percent != null
        ? PercentDiscount(percent)
        : FixedDiscount(amount!),
    maxUses: jsonOptInt(json, 'max_uses'),
    usedCount: jsonInt(json, 'used_count'),
    expiresAt: jsonOptDate(json, 'expires_at'),
    active: jsonBool(json, 'active'),
    status: status,
    locked: jsonBool(json, 'locked'),
    createdAt: DateTime.parse(jsonString(json, 'created_at')),
  );
}

/// The `teacher_save_coupon` parameters: all eight, with explicit nulls.
Map<String, Object?> couponDraftToParams(CouponDraft draft) => {
  'p_id': draft.id,
  'p_code': draft.code,
  'p_course_id': draft.courseId,
  'p_percent_off': switch (draft.discount) {
    PercentDiscount(:final percent) => percent,
    FixedDiscount() => null,
  },
  'p_amount_off_minor': switch (draft.discount) {
    PercentDiscount() => null,
    FixedDiscount(:final amountMinor) => amountMinor,
  },
  'p_max_uses': draft.maxUses,
  'p_expires_at': draft.expiresAt?.toUtc().toIso8601String(),
  'p_active': draft.active,
};
