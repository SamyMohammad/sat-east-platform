import 'package:equatable/equatable.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';

/// The student's newest proof of payment on an order.
final class PaymentProof extends Equatable {
  const PaymentProof({
    required this.reference,
    required this.sender,
    required this.screenshotPath,
    required this.submittedAt,
  });

  final String reference;
  final String sender;

  /// Object path in the `payment-proofs` bucket.
  final String screenshotPath;
  final DateTime submittedAt;

  @override
  List<Object?> get props => [reference, sender, screenshotPath, submittedAt];
}

/// One row of `list_payment_requests`: an order a reviewer may decide.
final class PaymentRequest extends Equatable {
  const PaymentRequest({
    required this.orderId,
    required this.status,
    required this.studentId,
    required this.studentEmail,
    required this.courseId,
    required this.courseTitle,
    required this.amountMinor,
    required this.currency,
    required this.createdAt,
    this.studentName,
    this.method,
    this.targetTestDate,
    this.decidedAt,
    this.rejectReason,
    this.proof,
  });

  final String orderId;
  final OrderStatus status;
  final String studentId;
  final String? studentName;
  final String studentEmail;
  final String courseId;
  final String courseTitle;
  final int amountMinor;
  final String currency;

  /// Null only for legacy gateway orders.
  final PaymentMethod? method;
  final DateTime? targetTestDate;
  final DateTime createdAt;
  final DateTime? decidedAt;
  final String? rejectReason;

  /// Null until the student submits a proof.
  final PaymentProof? proof;

  /// What to call the student in a list: the name, else the email.
  String get studentLabel {
    final name = studentName;
    return name == null || name.trim().isEmpty ? studentEmail : name;
  }

  @override
  List<Object?> get props => [
    orderId,
    status,
    studentId,
    studentName,
    studentEmail,
    courseId,
    courseTitle,
    amountMinor,
    currency,
    method,
    targetTestDate,
    createdAt,
    decidedAt,
    rejectReason,
    proof,
  ];
}
