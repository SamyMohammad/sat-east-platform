import 'package:equatable/equatable.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:sat_east_client/features/payments/domain/entities/receiver.dart';

/// A manual-transfer order. [amountMinor] is the server-locked amount in minor
/// units; the client never computes or changes it.
final class Order extends Equatable {
  const Order({
    required this.id,
    required this.courseId,
    required this.status,
    required this.amountMinor,
    required this.currency,
    this.courseTitle,
    this.courseSlug,
    this.method,
    this.targetTestDate,
    this.expiresAt,
    this.createdAt,
    this.decidedAt,
    this.rejectReason,
    this.receiver,
  });

  final String id;
  final String courseId;
  final OrderStatus status;
  final int amountMinor;
  final String currency;

  /// Absent from the `create_order` response; present in `get_my_orders`.
  final String? courseTitle;
  final String? courseSlug;

  /// Null only for legacy gateway orders.
  final PaymentMethod? method;
  final DateTime? targetTestDate;
  final DateTime? expiresAt;

  /// Absent from the `create_order` response.
  final DateTime? createdAt;
  final DateTime? decidedAt;

  /// Only while [status] is rejected.
  final String? rejectReason;

  /// Only while awaiting payment or rejected.
  final Receiver? receiver;

  @override
  List<Object?> get props => [
    id,
    courseId,
    status,
    amountMinor,
    currency,
    courseTitle,
    courseSlug,
    method,
    targetTestDate,
    expiresAt,
    createdAt,
    decidedAt,
    rejectReason,
    receiver,
  ];
}
