import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/data/datasources/coupons_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/coupons_repository.dart';

class CouponsRepositoryImpl implements CouponsRepository {
  CouponsRepositoryImpl(this._remote);

  final CouponsRemoteDataSource _remote;

  @override
  Future<Result<List<Coupon>>> list() => _remote.list();

  @override
  Future<Result<String>> save(CouponDraft draft) => _remote.save(draft);
}
