import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_request.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_requests_page.dart';

enum RequestsPhase { loading, loaded, error }

/// The Requests list: filter, page, rows and the selected order.
final class PaymentRequestsState extends Equatable {
  const PaymentRequestsState({
    this.phase = RequestsPhase.loading,
    this.status = OrderStatus.underReview,
    this.page = 1,
    this.data,
    this.error,
    this.selectedId,
  });

  final RequestsPhase phase;

  /// Null lists every status ("All").
  final OrderStatus? status;
  final int page;
  final PaymentRequestsPage? data;
  final AppError? error;
  final String? selectedId;

  /// The selected row, or null when it is not on the loaded page.
  PaymentRequest? get selected => data?.byId(selectedId);

  @override
  List<Object?> get props => [phase, status, page, data, error, selectedId];
}
