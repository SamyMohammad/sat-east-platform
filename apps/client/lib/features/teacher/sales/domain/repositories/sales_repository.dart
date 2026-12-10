import 'dart:typed_data';

import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_requests_page.dart';

/// Payment review for the teacher Sales area (PAY-03). Later tasks add
/// prices and assistants here.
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

  /// The proof screenshot's bytes. A missing object fails with
  /// `ErrorCodes.proofNotFound`.
  Future<Result<Uint8List>> downloadProof(String path);
}
