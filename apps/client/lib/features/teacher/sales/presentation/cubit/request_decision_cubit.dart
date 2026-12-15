import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_email_event.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/sales_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/request_decision_state.dart';

/// Approves, rejects or refunds one request. The screen listens for
/// [RequestDecisionStateX.needsRefresh] and re-reads the list and the badge.
class RequestDecisionCubit extends Cubit<RequestDecisionState> {
  RequestDecisionCubit(this._repository) : super(const RequestDecisionIdle());

  final SalesRepository _repository;

  Future<void> approve(String orderId) => _run(
    RequestDecision.approve,
    orderId,
    () => _repository.approve(orderId),
  );

  /// Refunds an approved order; the server enforces the refund window.
  Future<void> refund(String orderId) => _run(
    RequestDecision.refund,
    orderId,
    () => _repository.refund(orderId),
  );

  /// [reason] is trimmed and must be 1-500 characters (the server re-checks).
  Future<void> reject(String orderId, String reason) async {
    final trimmed = reason.trim();
    if (trimmed.isEmpty || trimmed.length > 500) return;
    await _run(
      RequestDecision.reject,
      orderId,
      () => _repository.reject(orderId, trimmed),
    );
  }

  Future<void> _run(
    RequestDecision decision,
    String orderId,
    Future<Result<void>> Function() call,
  ) async {
    if (isClosed || state is RequestDecisionSubmitting) return;
    emit(RequestDecisionSubmitting(decision));
    final result = await call();
    if (isClosed) return;
    switch (result) {
      case Success():
        // Fire and forget: a failed email never blocks or reverses the
        // decision. A refund has no email (spec S5-3).
        final event = switch (decision) {
          RequestDecision.approve => PaymentEmailEvent.approved,
          RequestDecision.reject => PaymentEmailEvent.rejected,
          RequestDecision.refund => null,
        };
        if (event != null) {
          unawaited(_repository.notifyPayment(orderId, event));
        }
        emit(RequestDecisionSucceeded(decision));
      case Failure(:final error):
        emit(RequestDecisionFailed(decision, error));
    }
  }
}
