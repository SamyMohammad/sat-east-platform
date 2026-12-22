import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/files/file_picker_service.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_email_event.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';

abstract interface class PaymentsRepository {
  /// The server computes and locks the amount; [testDate] is a calendar day.
  Future<Result<Order>> createOrder({
    required String courseId,
    required PaymentMethod method,
    required DateTime testDate,
    String? couponCode,
  });

  Future<Result<void>> cancelOrder(String orderId);

  /// Uploads [proof] and then submits the order for review.
  Future<Result<void>> submitProof({
    required String orderId,
    required String reference,
    required String sender,
    required PickedImage proof,
  });

  /// Best-effort email after an action succeeded; the result is informational.
  Future<Result<void>> notifyPayment(String orderId, PaymentEmailEvent event);

  /// The refund window in hours (server setting `refund_window_hours`).
  Future<Result<int>> getRefundWindowHours();

  /// The caller's orders, newest first.
  Future<Result<List<Order>>> getMyOrders({String? courseId});
}
