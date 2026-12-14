import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';

import '../coupons_fixtures.dart';

void main() {
  group('CouponStatus', () {
    test('PAY-05: parses every wire value', () {
      expect(CouponStatus.tryParse('active'), CouponStatus.active);
      expect(CouponStatus.tryParse('inactive'), CouponStatus.inactive);
      expect(CouponStatus.tryParse('expired'), CouponStatus.expired);
      expect(CouponStatus.tryParse('used_up'), CouponStatus.usedUp);
    });

    test('PAY-05: an unknown value is null', () {
      expect(CouponStatus.tryParse('paused'), isNull);
      expect(CouponStatus.tryParse(null), isNull);
    });
  });

  group('couponExpiryInstant', () {
    test('PAY-05: is the next local midnight as UTC', () {
      final instant = couponExpiryInstant(DateTime(2026, 6, 15, 18, 30));
      expect(instant.isUtc, isTrue);
      expect(instant, DateTime(2026, 6, 16).toUtc());
    });

    test('PAY-05: 31 December rolls over to 1 January', () {
      expect(
        couponExpiryInstant(DateTime(2026, 12, 31)),
        DateTime(2027).toUtc(),
      );
    });

    test('PAY-05: the last day round-trips', () {
      for (final day in [
        DateTime(2026, 1, 31),
        DateTime(2026, 2, 28),
        DateTime(2026, 12, 31),
        DateTime(2028, 2, 29),
      ]) {
        expect(couponLastDay(couponExpiryInstant(day)), day);
      }
    });

    test('PAY-05: couponLastDay is the day before the midnight', () {
      expect(
        couponLastDay(DateTime(2027).toUtc()),
        DateTime(2026, 12, 31),
      );
    });
  });

  group('Coupon.toDraft', () {
    test('PAY-05: resends every field, with the new active flag', () {
      final source = coupon(
        extra: {'percent_off': null, 'amount_off_minor': 20050},
      );
      final draft = source.toDraft(active: false);
      expect(draft.id, 'cp1');
      expect(draft.code, 'SPRING10');
      expect(draft.courseId, 'c1');
      expect(draft.discount, const FixedDiscount(20050));
      expect(draft.maxUses, 20);
      expect(draft.expiresAt, source.expiresAt);
      expect(draft.active, isFalse);
    });

    test('PAY-05: keeps the active flag when none is given', () {
      expect(coupon().toDraft().active, isTrue);
    });
  });
}
