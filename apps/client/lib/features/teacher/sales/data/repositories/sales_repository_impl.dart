import 'dart:typed_data';

import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/data/datasources/payment_notify_remote_data_source.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_email_event.dart';
import 'package:sat_east_client/features/teacher/sales/data/datasources/sales_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/assistant.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/course_price.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_requests_page.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/transfer_details.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/sales_repository.dart';

class SalesRepositoryImpl implements SalesRepository {
  SalesRepositoryImpl(this._remote, this._notify);

  final SalesRemoteDataSource _remote;
  final PaymentNotifyRemoteDataSource _notify;

  @override
  Future<Result<int>> pendingCount() => _remote.pendingCount();

  @override
  Future<Result<PaymentRequestsPage>> listRequests({
    required OrderStatus? status,
    required int page,
  }) => _remote.listRequests(status: status, page: page);

  @override
  Future<Result<void>> approve(String orderId) => _remote.approve(orderId);

  @override
  Future<Result<void>> reject(String orderId, String reason) =>
      _remote.reject(orderId, reason);

  @override
  Future<Result<void>> notifyPayment(String orderId, PaymentEmailEvent event) =>
      _notify.notify(orderId, event);

  @override
  Future<Result<void>> refund(String orderId) => _remote.refund(orderId);

  @override
  Future<Result<Uint8List>> downloadProof(String path) =>
      _remote.downloadProof(path);

  @override
  Future<Result<List<CoursePrice>>> listPrices() => _remote.listPrices();

  @override
  Future<Result<void>> setPrice(String courseId, int amountMinor) =>
      _remote.setPrice(courseId, amountMinor);

  @override
  Future<Result<TransferDetails>> getPaymentSettings() =>
      _remote.getPaymentSettings();

  @override
  Future<Result<TransferDetails>> savePaymentSettings(
    TransferDetails details,
  ) => _remote.savePaymentSettings(details);

  @override
  Future<Result<List<Assistant>>> listAssistants() => _remote.listAssistants();

  @override
  Future<Result<void>> setAssistant(String email, {required bool enabled}) =>
      _remote.setAssistant(email, enabled: enabled);
}
