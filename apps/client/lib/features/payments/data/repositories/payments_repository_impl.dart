import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/files/file_picker_service.dart';
import 'package:sat_east_client/features/payments/data/datasources/payment_notify_remote_data_source.dart';
import 'package:sat_east_client/features/payments/data/datasources/payments_remote_data_source.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_email_event.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:sat_east_client/features/payments/domain/repositories/payments_repository.dart';

class PaymentsRepositoryImpl implements PaymentsRepository {
  PaymentsRepositoryImpl(this._remote, this._notify);

  final PaymentsRemoteDataSource _remote;
  final PaymentNotifyRemoteDataSource _notify;

  @override
  Future<Result<Order>> createOrder({
    required String courseId,
    required PaymentMethod method,
    required DateTime testDate,
    String? couponCode,
  }) => _remote.createOrder(
    courseId: courseId,
    method: method,
    testDate: testDate,
    couponCode: couponCode,
  );

  @override
  Future<Result<void>> cancelOrder(String orderId) =>
      _remote.cancelOrder(orderId);

  @override
  Future<Result<void>> submitProof({
    required String orderId,
    required String reference,
    required String sender,
    required PickedImage proof,
  }) async {
    final uploaded = await _remote.uploadProof(orderId, proof);
    return switch (uploaded) {
      Failure(:final error) => Failure(error),
      Success(:final value) => _remote.submitProof(
        orderId: orderId,
        reference: reference,
        sender: sender,
        path: value,
      ),
    };
  }

  @override
  Future<Result<void>> notifyPayment(String orderId, PaymentEmailEvent event) =>
      _notify.notify(orderId, event);

  @override
  Future<Result<int>> getRefundWindowHours() => _remote.getRefundWindowHours();

  @override
  Future<Result<List<Order>>> getMyOrders({String? courseId}) =>
      _remote.getMyOrders(courseId: courseId);
}
