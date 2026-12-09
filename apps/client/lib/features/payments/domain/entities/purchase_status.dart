import 'package:equatable/equatable.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';

/// Where a student stands on buying one course.
sealed class PurchaseStatus extends Equatable {
  const PurchaseStatus();

  @override
  List<Object?> get props => const [];
}

final class PurchaseNone extends PurchaseStatus {
  const PurchaseNone();
}

final class PurchaseAwaitingPayment extends PurchaseStatus {
  const PurchaseAwaitingPayment(this.order);
  final Order order;

  @override
  List<Object?> get props => [order];
}

final class PurchaseUnderReview extends PurchaseStatus {
  const PurchaseUnderReview(this.order);
  final Order order;

  @override
  List<Object?> get props => [order];
}

final class PurchaseRejected extends PurchaseStatus {
  const PurchaseRejected(this.order);
  final Order order;

  @override
  List<Object?> get props => [order];
}

final class PurchaseEnrolled extends PurchaseStatus {
  const PurchaseEnrolled();
}
