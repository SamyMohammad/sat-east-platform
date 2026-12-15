import 'dart:typed_data';

import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_email_event.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/assistant.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/course_price.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_requests_page.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/transfer_details.dart';

/// The teacher Sales area: payment review (PAY-03), prices and transfer
/// details (ADM-05) and assistants (ADM-08).
abstract interface class SalesRepository {
  /// Requests waiting for a decision (`under_review`).
  Future<Result<int>> pendingCount();

  /// One page of requests; a null [status] lists every status.
  Future<Result<PaymentRequestsPage>> listRequests({
    required OrderStatus? status,
    required int page,
  });

  Future<Result<void>> approve(String orderId);

  /// [reason] is 1-500 characters, already trimmed.
  Future<Result<void>> reject(String orderId, String reason);

  /// Best-effort email after a decision succeeded; the result is informational.
  Future<Result<void>> notifyPayment(String orderId, PaymentEmailEvent event);

  /// Refunds an approved order and removes the student's access. Fails with
  /// `refund_window_closed`, `invalid_state` or `forbidden` (assistants).
  Future<Result<void>> refund(String orderId);

  /// The proof screenshot's bytes. A missing object fails with
  /// `ErrorCodes.proofNotFound`.
  Future<Result<Uint8List>> downloadProof(String path);

  /// Every course with its current EGP price (null when none is set).
  Future<Result<List<CoursePrice>>> listPrices();

  /// [amountMinor] is above zero; existing orders keep their locked amount.
  Future<Result<void>> setPrice(String courseId, int amountMinor);

  Future<Result<TransferDetails>> getPaymentSettings();

  /// Returns what the server stored.
  Future<Result<TransferDetails>> savePaymentSettings(TransferDetails details);

  Future<Result<List<Assistant>>> listAssistants();

  /// Grants ([enabled]) or removes the assistant role of the account with
  /// [email]. Fails with `student_not_found` or `forbidden` (teachers and
  /// parents).
  Future<Result<void>> setAssistant(String email, {required bool enabled});
}
