import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:sat_east_client/features/payments/domain/entities/receiver.dart';

/// Parses one order object (`create_order.order` merged with its receiver, or
/// a `get_my_orders` row). Throws [FormatException] on malformed input.
Order orderFromJson(Map<String, Object?> json) {
  final method = PaymentMethod.tryParse(_optString(json, 'payment_method'));
  final status = OrderStatus.tryParse(_optString(json, 'status'));
  if (status == null) throw const FormatException('status');
  final amount = json['amount_minor'];
  if (amount is! int || amount < 0) throw const FormatException('amount_minor');
  return Order(
    id: _string(json, 'id'),
    courseId: _string(json, 'course_id'),
    status: status,
    amountMinor: amount,
    currency: _string(json, 'currency'),
    courseTitle: _optString(json, 'course_title'),
    courseSlug: _optString(json, 'course_slug'),
    method: method,
    targetTestDate: _optDate(json, 'target_test_date'),
    expiresAt: _optDate(json, 'expires_at'),
    createdAt: _optDate(json, 'created_at'),
    decidedAt: _optDate(json, 'decided_at'),
    rejectReason: _optString(json, 'reject_reason'),
    receiver: _receiver(method, json['receiver']),
  );
}

Receiver? _receiver(PaymentMethod? method, Object? raw) {
  if (raw == null || method == null) return null;
  if (raw is! Map) throw const FormatException('receiver');
  final json = raw.cast<String, Object?>();
  return switch (method) {
    PaymentMethod.instapay => InstapayReceiver(
      ipa: _textOrEmpty(json, 'ipa'),
      receiverName: _textOrEmpty(json, 'receiver_name'),
    ),
    PaymentMethod.wallet => WalletReceiver(
      number: _textOrEmpty(json, 'number'),
      provider: _textOrEmpty(json, 'provider'),
      receiverName: _textOrEmpty(json, 'receiver_name'),
    ),
  };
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

// Receiver details are teacher-entered and may be absent until configured.
String _textOrEmpty(Map<String, Object?> json, String key) =>
    _optString(json, key) ?? '';

DateTime? _optDate(Map<String, Object?> json, String key) {
  final value = _optString(json, key);
  return value == null ? null : DateTime.parse(value);
}
