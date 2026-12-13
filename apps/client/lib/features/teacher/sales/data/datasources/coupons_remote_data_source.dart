import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:sat_east_client/features/teacher/sales/data/datasources/sales_rpc.dart';
import 'package:sat_east_client/features/teacher/sales/data/models/coupon_model.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';

/// Coupon admin RPCs (PAY-05). Maps boundary exceptions to an [AppError].
class CouponsRemoteDataSource {
  CouponsRemoteDataSource(this._rpc);

  final RpcCaller _rpc;

  Future<Result<List<Coupon>>> list() =>
      callSalesRpc(_rpc, 'teacher_list_coupons', const {}, couponsFromJson);

  Future<Result<String>> save(CouponDraft draft) => callSalesRpc(
    _rpc,
    'teacher_save_coupon',
    couponDraftToParams(draft),
    _savedId,
  );
}

String _savedId(Object? json) {
  if (json case {'ok': true, 'id': final String id} when id.isNotEmpty) {
    return id;
  }
  throw const FormatException('teacher_save_coupon: bad payload');
}
