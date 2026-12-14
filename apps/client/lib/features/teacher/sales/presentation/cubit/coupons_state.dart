import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';

enum CouponsPhase { loading, loaded, error }

/// The Coupons tab: the list, plus the coupon being activated or deactivated.
final class CouponsState extends Equatable {
  const CouponsState({
    this.phase = CouponsPhase.loading,
    this.coupons = const [],
    this.error,
    this.busyId,
    this.actionError,
  });

  final CouponsPhase phase;
  final List<Coupon> coupons;

  /// Why the list could not load (phase `error`).
  final AppError? error;

  /// The coupon whose active flag is being saved.
  final String? busyId;

  /// Why the last activate or deactivate failed; the list is unchanged.
  final AppError? actionError;

  @override
  List<Object?> get props => [phase, coupons, error, busyId, actionError];
}
