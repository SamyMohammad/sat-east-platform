import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:sat_east_client/features/teacher/sales/data/models/json_fields.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_request.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_requests_page.dart';

/// Parses the `list_payment_requests` payload. Throws [FormatException] on
/// malformed input.
PaymentRequestsPage paymentRequestsPageFromJson(Object? raw) {
  if (raw is! Map) throw const FormatException('page');
  final json = raw.cast<String, Object?>();
  final rows = json['rows'];
  if (rows is! List) throw const FormatException('rows');
  return PaymentRequestsPage(
    total: jsonInt(json, 'total'),
    page: jsonInt(json, 'page'),
    pageSize: jsonInt(json, 'page_size'),
    rows: [
      for (final row in rows)
        paymentRequestFromJson(
          row is Map
              ? row.cast<String, Object?>()
              : throw const FormatException('row'),
        ),
    ],
  );
}

PaymentRequest paymentRequestFromJson(Map<String, Object?> json) {
  final status = OrderStatus.tryParse(jsonOptString(json, 'status'));
  if (status == null) throw const FormatException('status');
  final amount = jsonInt(json, 'amount_minor');
  return PaymentRequest(
    orderId: jsonString(json, 'order_id'),
    status: status,
    studentId: jsonOptString(json, 'student_id'),
    studentName: jsonOptString(json, 'student_name'),
    studentEmail: jsonOptString(json, 'student_email'),
    courseId: jsonString(json, 'course_id'),
    courseTitle: jsonString(json, 'course_title'),
    amountMinor: amount,
    currency: jsonString(json, 'currency'),
    method: PaymentMethod.tryParse(jsonOptString(json, 'payment_method')),
    targetTestDate: jsonOptDate(json, 'target_test_date'),
    createdAt: DateTime.parse(jsonString(json, 'created_at')),
    decidedAt: jsonOptDate(json, 'decided_at'),
    rejectReason: jsonOptString(json, 'reject_reason'),
    proof: _proof(json['proof']),
  );
}

PaymentProof? _proof(Object? raw) {
  if (raw == null) return null;
  if (raw is! Map) throw const FormatException('proof');
  final json = raw.cast<String, Object?>();
  return PaymentProof(
    reference: jsonString(json, 'reference'),
    sender: jsonString(json, 'sender'),
    screenshotPath: jsonString(json, 'screenshot_path'),
    submittedAt: DateTime.parse(jsonString(json, 'created_at')),
  );
}
