import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/coupons_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/coupons_state.dart';

class CouponsCubit extends Cubit<CouponsState> {
  CouponsCubit(this._repository) : super(const CouponsState());

  final CouponsRepository _repository;
  int _generation = 0;

  /// Reads the list with the loading state (first load and retry).
  Future<void> load() => _read(silent: false);

  /// Re-reads the list without a loading flash; a failure keeps the old list.
  Future<void> refresh() => _read(silent: true);

  /// Saves [coupon] with the new active flag, then re-reads the list. A second
  /// call is ignored while one runs.
  Future<void> setActive(Coupon coupon, {required bool active}) async {
    if (isClosed || state.busyId != null) return;
    emit(
      CouponsState(
        phase: state.phase,
        coupons: state.coupons,
        busyId: coupon.id,
      ),
    );
    final result = await _repository.save(coupon.toDraft(active: active));
    if (isClosed) return;
    switch (result) {
      case Success():
        emit(CouponsState(phase: state.phase, coupons: state.coupons));
        await refresh();
      case Failure(:final error):
        emit(
          CouponsState(
            phase: state.phase,
            coupons: state.coupons,
            actionError: error,
          ),
        );
    }
  }

  Future<void> _read({required bool silent}) async {
    if (isClosed) return;
    final generation = ++_generation;
    if (!silent) emit(const CouponsState());
    final result = await _repository.list();
    // A newer read supersedes this one.
    if (isClosed || generation != _generation) return;
    switch (result) {
      case Success(:final value):
        emit(
          CouponsState(
            phase: CouponsPhase.loaded,
            coupons: value,
            busyId: state.busyId,
          ),
        );
      case Failure(:final error):
        if (silent && state.phase == CouponsPhase.loaded) return;
        emit(CouponsState(phase: CouponsPhase.error, error: error));
    }
  }
}
