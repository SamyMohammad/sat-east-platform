import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/auth/domain/repositories/auth_repository.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/purchase_status.dart';
import 'package:sat_east_client/features/payments/domain/repositories/payments_repository.dart';

/// Shared by the course page and checkout: an active enrolment wins (an
/// expired one does not, the student can re-buy), then the open order
/// (the server allows at most one per course), otherwise none.
class GetCoursePurchaseStatus {
  GetCoursePurchaseStatus(this._payments, this._auth);

  final PaymentsRepository _payments;
  final AuthRepository _auth;

  Future<Result<PurchaseStatus>> call(String courseId) async {
    final enrollments = await _auth.listMyEnrollments();
    switch (enrollments) {
      case Failure(:final error):
        return Failure(error);
      case Success(:final value):
        if (value.any((e) => e.courseId == courseId && !e.isExpired)) {
          return const Success(PurchaseEnrolled());
        }
    }
    final orders = await _payments.getMyOrders(courseId: courseId);
    switch (orders) {
      case Failure(:final error):
        return Failure(error);
      case Success(:final value):
        final open = _firstOpen(value, courseId);
        if (open == null) return const Success(PurchaseNone());
        return Success(switch (open.status) {
          OrderStatus.awaitingPayment => PurchaseAwaitingPayment(open),
          OrderStatus.underReview => PurchaseUnderReview(open),
          OrderStatus.rejected => PurchaseRejected(open),
          // Unreachable: _firstOpen only returns open statuses.
          OrderStatus.approved ||
          OrderStatus.expired ||
          OrderStatus.refunded ||
          OrderStatus.cancelled => const PurchaseNone(),
        });
    }
  }

  // The list is newest first, so the first match is the current order.
  static Order? _firstOpen(List<Order> orders, String courseId) {
    for (final order in orders) {
      if (order.courseId == courseId && order.status.isOpen) return order;
    }
    return null;
  }
}
