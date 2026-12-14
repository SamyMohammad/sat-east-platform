import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/price.dart';
import 'package:sat_east_client/features/catalogue/presentation/price_format.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_dates.dart';

/// User-facing copy of the Coupons tab (English only).
abstract final class CouponsCopy {
  static const title = 'Coupons';
  static const note =
      'Students type a coupon at checkout. Requests already sent keep their '
      'price.';
  static const newCoupon = 'New coupon';
  static const edit = 'Edit';
  static const activate = 'Activate';
  static const deactivate = 'Deactivate';
  static const cancel = 'Cancel';
  static const save = 'Save';
  static const loadErrorTitle = "Couldn't load coupons";
  static const emptyTitle = 'No coupons yet';
  static const emptyBody = 'Create a coupon to give students a discount.';
  static const allCourses = 'All courses';
  static const noExpiry = 'No expiry';

  static String discount(CouponDiscount discount) => switch (discount) {
    PercentDiscount(:final percent) => '$percent% off',
    FixedDiscount(:final amountMinor) =>
      '${formatPrice(Price(currency: 'EGP', amountMinor: amountMinor))} off',
  };

  static String usage(int used, int? max) =>
      max == null ? '$used used' : '$used of $max used';

  static String expiry(DateTime? expiresAt) =>
      expiresAt == null ? noExpiry : 'Through ${lastDay(expiresAt)}';

  static String lastDay(DateTime expiresAt) =>
      formatSalesDay(couponLastDay(expiresAt));

  static String status(CouponStatus status) => switch (status) {
    CouponStatus.active => 'Active',
    CouponStatus.inactive => 'Inactive',
    CouponStatus.expired => 'Expired',
    CouponStatus.usedUp => 'Used up',
  };

  // Deactivate confirmation.
  static const deactivateTitle = 'Deactivate this coupon?';
  static const deactivateBody =
      "New requests can't use it. Requests already sent keep their price.";

  // Form.
  static const createTitle = 'New coupon';
  static const editTitle = 'Edit coupon';
  static const codeLabel = 'Code';
  static const codeHint = 'Letters, numbers, - and _ (3 to 32)';
  static const codeFixed = "The code can't change after it is created.";
  static const codeInvalid = 'Use 3 to 32 letters, numbers, - or _.';
  static const typePercent = 'Percent';
  static const typeFixed = 'Fixed amount';
  static const typeLabel = 'Discount type';
  static const percentLabel = 'Percent off';
  static const percentHint = 'Whole number from 1 to 99';
  static const percentInvalid = 'Enter a whole number from 1 to 99.';
  static const amountLabel = 'Amount off';
  static const amountHint = 'Whole pounds';
  static const amountInvalid = 'Enter a whole number of pounds above 0.';
  static const courseLabel = 'Course';
  static const draftSuffix = ' (draft)';
  static const maxUsesLabel = 'Max uses';
  static const maxUsesHint = 'Leave empty for no limit';
  static const maxUsesInvalid = 'Enter a whole number above 0, or leave empty.';
  static const lastDayLabel = 'Last day';
  static const pickDay = 'Choose a day';
  static const clearDay = 'Clear';
  static const lockedNote =
      "An order already uses this coupon, so its discount and course can't "
      'change.';
  static const coursesLoadError = "Couldn't load the courses.";
  static const retry = 'Try again';
  static const saved = 'Coupon saved';

  static String saveError(String code) => switch (code) {
    ErrorCodes.couponCodeTaken =>
      'That code is already used by another coupon.',
    ErrorCodes.couponCoversPrice =>
      'This discount covers the whole price. Use a smaller discount, or give '
          'free access with an activation code.',
    ErrorCodes.inUse => lockedNote,
    ErrorCodes.couponNotFound => 'This coupon no longer exists.',
    _ => PaymentsCopy.errorBody(code),
  };
}
