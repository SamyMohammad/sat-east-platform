import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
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
    total: _int(json, 'total'),
    page: _int(json, 'page'),
    pageSize: _int(json, 'page_size'),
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
  final status = OrderStatus.tryParse(_optString(json, 'status'));
  if (status == null) throw const FormatException('status');
  final amount = _int(json, 'amount_minor');
  return PaymentRequest(
    orderId: _string(json, 'order_id'),
    status: status,
    studentId: _string(json, 'student_id'),
    studentName: _optString(json, 'student_name'),
    studentEmail: _string(json, 'student_email'),
    courseId: _string(json, 'course_id'),
    courseTitle: _string(json, 'course_title'),
    amountMinor: amount,
    currency: _string(json, 'currency'),
    method: PaymentMethod.tryParse(_optString(json, 'payment_method')),
    targetTestDate: _optDate(json, 'target_test_date'),
    createdAt: DateTime.parse(_string(json, 'created_at')),
    decidedAt: _optDate(json, 'decided_at'),
    rejectReason: _optString(json, 'reject_reason'),
    proof: _proof(json['proof']),
  );
}

PaymentProof? _proof(Object? raw) {
  if (raw == null) return null;
  if (raw is! Map) throw const FormatException('proof');
  final json = raw.cast<String, Object?>();
  return PaymentProof(
    reference: _string(json, 'reference'),
    sender: _string(json, 'sender'),
    screenshotPath: _string(json, 'screenshot_path'),
    submittedAt: DateTime.parse(_string(json, 'created_at')),
  );
}

int _int(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! int || value < 0) throw FormatException(key);
  return value;
}

String _string(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) throw FormatException(key);
  return value;
}

String? _optString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) throw FormatException(key);
  return value;
}

DateTime? _optDate(Map<String, Object?> json, String key) {
  final value = _optString(json, key);
  return value == null ? null : DateTime.parse(value);
}
