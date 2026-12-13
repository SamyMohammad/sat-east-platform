import 'dart:async';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/data/models/coupon_model.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/coupons_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/coupon_form_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/coupons_cubit.dart';

import '../course_builder/builder_fixtures.dart';

/// One `teacher_list_coupons` row; override any key.
Map<String, Object?> couponJson({
  String id = 'cp1',
  String code = 'SPRING10',
  Map<String, Object?> extra = const {},
}) => {
  'id': id,
  'code': code,
  'course_id': 'c1',
  'course_title': 'SAT Math',
  'percent_off': 10,
  'amount_off_minor': null,
  'currency': null,
  'max_uses': 20,
  'used_count': 3,
  // Last day 31 Dec 2026 whatever the machine's time zone.
  'expires_at': couponExpiryInstant(DateTime(2026, 12, 31)).toIso8601String(),
  'active': true,
  'status': 'active',
  'locked': false,
  'created_at': '2026-12-01T10:00:00Z',
  ...extra,
};

Coupon coupon({
  String id = 'cp1',
  String code = 'SPRING10',
  Map<String, Object?> extra = const {},
}) => couponFromJson(couponJson(id: id, code: code, extra: extra));

class FakeCouponsRepository implements CouponsRepository {
  List<Coupon> coupons = [];
  AppError? listError;
  Completer<Result<List<Coupon>>>? listGate;
  int listCalls = 0;

  Result<String> saveResult = const Success('cp-new');
  Completer<Result<String>>? saveGate;
  final saves = <CouponDraft>[];

  @override
  Future<Result<List<Coupon>>> list() {
    listCalls++;
    final gate = listGate;
    if (gate != null) return gate.future;
    final error = listError;
    return Future.value(error == null ? Success(coupons) : Failure(error));
  }

  @override
  Future<Result<String>> save(CouponDraft draft) {
    saves.add(draft);
    return saveGate?.future ?? Future.value(saveResult);
  }
}

void registerCouponsFakes({
  FakeCouponsRepository? repository,
  FakeBuilderRepository? courses,
}) {
  final repo = repository ?? FakeCouponsRepository();
  final builder = courses ?? FakeBuilderRepository();
  getIt
    ..registerFactory<CouponsCubit>(() => CouponsCubit(repo))
    ..registerFactory<CouponFormCubit>(() => CouponFormCubit(repo, builder));
}

Future<void> unregisterCouponsFakes() async {
  if (getIt.isRegistered<CouponsCubit>()) {
    await getIt.unregister<CouponsCubit>();
  }
  if (getIt.isRegistered<CouponFormCubit>()) {
    await getIt.unregister<CouponFormCubit>();
  }
}
