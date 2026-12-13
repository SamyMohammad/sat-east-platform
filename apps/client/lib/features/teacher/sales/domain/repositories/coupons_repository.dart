import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';

abstract interface class CouponsRepository {
  Future<Result<List<Coupon>>> list();

  /// Creates (null `draft.id`) or edits a coupon; the value is its id.
  Future<Result<String>> save(CouponDraft draft);
}
