import 'package:equatable/equatable.dart';

/// What the server reports for a coupon right now (`teacher_list_coupons`).
enum CouponStatus {
  active('active'),
  inactive('inactive'),
  expired('expired'),
  usedUp('used_up');

  const CouponStatus(this.wireName);

  final String wireName;

  static CouponStatus? tryParse(String? wire) {
    for (final status in values) {
      if (status.wireName == wire) return status;
    }
    return null;
  }
}

/// The discount of a coupon: a percentage or a fixed EGP amount.
sealed class CouponDiscount extends Equatable {
  const CouponDiscount();
}

final class PercentDiscount extends CouponDiscount {
  const PercentDiscount(this.percent);

  final int percent;

  @override
  List<Object?> get props => [percent];
}

final class FixedDiscount extends CouponDiscount {
  const FixedDiscount(this.amountMinor);

  final int amountMinor;

  @override
  List<Object?> get props => [amountMinor];
}

class Coupon extends Equatable {
  const Coupon({
    required this.id,
    required this.code,
    required this.discount,
    required this.usedCount,
    required this.active,
    required this.status,
    required this.locked,
    required this.createdAt,
    this.courseId,
    this.courseTitle,
    this.maxUses,
    this.expiresAt,
  });

  final String id;
  final String code;

  /// Null means "All courses".
  final String? courseId;
  final String? courseTitle;
  final CouponDiscount discount;
  final int? maxUses;
  final int usedCount;
  final DateTime? expiresAt;
  final bool active;
  final CouponStatus status;

  /// An order already uses this coupon, so its discount and course are fixed.
  final bool locked;
  final DateTime createdAt;

  /// This coupon as a save request with [active] changed (or kept). Every
  /// other field is resent exactly as stored.
  CouponDraft toDraft({bool? active}) => CouponDraft(
    id: id,
    code: code,
    courseId: courseId,
    discount: discount,
    maxUses: maxUses,
    expiresAt: expiresAt,
    active: active ?? this.active,
  );

  @override
  List<Object?> get props => [
    id,
    code,
    courseId,
    courseTitle,
    discount,
    maxUses,
    usedCount,
    expiresAt,
    active,
    status,
    locked,
    createdAt,
  ];
}

/// The input of `teacher_save_coupon`. A null [id] creates a coupon.
class CouponDraft extends Equatable {
  const CouponDraft({
    required this.code,
    required this.discount,
    required this.active,
    this.id,
    this.courseId,
    this.maxUses,
    this.expiresAt,
  });

  final String? id;
  final String code;
  final String? courseId;
  final CouponDiscount discount;
  final int? maxUses;

  /// The instant the coupon stops working (see [couponExpiryInstant]).
  final DateTime? expiresAt;
  final bool active;

  @override
  List<Object?> get props => [
    id,
    code,
    courseId,
    discount,
    maxUses,
    expiresAt,
    active,
  ];
}

/// The instant a coupon whose last day is [day] expires: the next local
/// midnight, as UTC (S4-5).
DateTime couponExpiryInstant(DateTime day) =>
    DateTime(day.year, day.month, day.day + 1).toUtc();

/// The last day a coupon with [expiresAt] still works, as a local calendar
/// day. The inverse of [couponExpiryInstant].
DateTime couponLastDay(DateTime expiresAt) {
  final last = expiresAt.toLocal().subtract(const Duration(microseconds: 1));
  return DateTime(last.year, last.month, last.day);
}
